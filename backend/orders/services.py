"""Pricing + order placement logic. All money maths lives here so the cart,
checkout preview and the persisted order can never disagree."""
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.utils import timezone

from core.utils import money
from promotions.models import CouponRedemption

from .models import Cart, CartItem, Order, OrderItem, OrderStatusLog


class CartError(Exception):
    pass


def get_cart(user, create=True):
    cart = Cart.objects.filter(user=user).first()
    if not cart and create:
        cart = Cart.objects.create(user=user)
    return cart


def gold_membership(user):
    """Lazy import keeps orders independent from the growth app at import time."""
    try:
        from growth.models import active_membership
    except Exception:  # pragma: no cover - growth always present in prod
        return None
    return active_membership(user)


def calculate_totals(cart, coupon=None, wallet_used=0, tip=0, restaurant=None,
                     rain=False):
    """Returns the full bill breakdown for the cart.

    Mirrors the live Zomato bill: item total, delivery fee (waived above the
    threshold or for Gold members), packaging, GST, platform fee, optional rain
    surge, tip, coupon discount and wallet redemption.
    """
    restaurant = restaurant or cart.restaurant
    subtotal = sum((item.line_total for item in cart.items.all()), Decimal("0"))
    subtotal = money(subtotal)

    membership = gold_membership(cart.user)
    plan = membership.plan if membership else None

    delivery_fee = Decimal(str(restaurant.delivery_fee if restaurant else settings.DELIVERY_FEE_DEFAULT))
    free_delivery_applied = False
    threshold = settings.FREE_DELIVERY_ABOVE
    if plan:
        threshold = min(threshold, plan.free_delivery_above)
    if subtotal >= threshold:
        delivery_fee = Decimal("0")
        free_delivery_applied = True
    packaging = Decimal(str(restaurant.packaging_charge if restaurant else settings.PACKAGING_CHARGE_DEFAULT))
    tax = money(subtotal * Decimal(str(settings.TAX_PERCENT)) / Decimal("100"))
    platform_fee = Decimal(str(settings.PLATFORM_FEE))

    rain_fee = Decimal("0")
    if rain:
        rain_fee = Decimal("0") if (plan and plan.surge_waived) else Decimal(str(settings.RAIN_FEE))

    discount = Decimal("0")
    coupon_error = None
    if coupon:
        amount, delivery_discount, coupon_error = coupon.validate_for(
            cart.user, subtotal, restaurant, delivery_fee=delivery_fee
        )
        discount = money(amount)
        delivery_fee = money(max(Decimal("0"), delivery_fee - Decimal(str(delivery_discount))))

    wallet_used = max(Decimal("0"), min(money(wallet_used), cart.user.wallet_balance))
    tip = max(Decimal("0"), money(tip))

    total = (subtotal + delivery_fee + packaging + tax + platform_fee + rain_fee + tip
             - discount - wallet_used)
    total = max(Decimal("0"), money(total))

    return {
        "item_count": cart.item_count,
        "subtotal": subtotal,
        "delivery_fee": money(delivery_fee),
        "packaging_charge": money(packaging),
        "tax_amount": tax,
        "platform_fee": money(platform_fee),
        "rain_fee": money(rain_fee),
        "discount": discount,
        "wallet_used": money(wallet_used),
        "tip": tip,
        "total": total,
        "savings": money(discount + (Decimal(str(restaurant.delivery_fee)) if subtotal >= settings.FREE_DELIVERY_ABOVE and restaurant else 0)),
        "coupon_error": coupon_error,
        "free_delivery_threshold": money(threshold),
        "amount_to_free_delivery": money(max(Decimal("0"), Decimal(str(threshold)) - subtotal)),
        "free_delivery_applied": free_delivery_applied,
        "is_gold": bool(plan),
        "gold_plan": plan.name if plan else None,
        "priority_delivery": bool(plan and plan.priority_delivery),
        "member_savings": money(
            (Decimal(str(restaurant.delivery_fee)) if (plan and free_delivery_applied and restaurant) else Decimal("0"))
            + (Decimal(str(settings.RAIN_FEE)) if (plan and plan.surge_waived and rain) else Decimal("0"))
        ),
    }


@transaction.atomic
def place_order(user, address, payment_method="cod", coupon_code=None, wallet_used=0,
                tip=0, instructions="", scheduled_for=None, rain=False):
    """Turn the live cart into an immutable order, then clear the cart."""
    cart = (
        Cart.objects.select_related("restaurant").filter(user=user).first()
    )
    if not cart or not cart.items.exists():
        raise CartError("Your cart is empty.")
    restaurant = cart.restaurant
    if restaurant is None:
        raise CartError("Select a restaurant before checkout.")
    if not restaurant.is_currently_open:
        raise CartError("This restaurant is currently closed. Please try again later.")

    subtotal = sum((item.line_total for item in cart.items.all()), Decimal("0"))
    if subtotal < restaurant.min_order:
        raise CartError(
            f"Minimum order value for {restaurant.name} is ₹{int(restaurant.min_order)}."
        )

    coupon = None
    if coupon_code:
        from promotions.models import Coupon

        coupon = Coupon.objects.filter(code=coupon_code.upper().strip(), is_active=True).first()
        if not coupon:
            raise CartError("Invalid coupon code.")

    scheduled_for = scheduled_for or cart.scheduled_for
    totals = calculate_totals(cart, coupon=coupon, wallet_used=wallet_used, tip=tip,
                              restaurant=restaurant, rain=rain)
    if totals["coupon_error"]:
        raise CartError(totals["coupon_error"])

    if payment_method == "wallet" and user.wallet_balance < totals["total"]:
        raise CartError("Insufficient wallet balance.")

    eta = restaurant.avg_prep_minutes + 18
    order = Order.objects.create(
        user=user,
        restaurant=restaurant,
        address=address,
        delivery_name=address.receiver_name or user.name,
        delivery_phone=address.receiver_phone or user.phone or "",
        delivery_address=address.full_address,
        delivery_latitude=address.latitude,
        delivery_longitude=address.longitude,
        payment_method=payment_method,
        payment_status=Order.PaymentStatus.PAID if payment_method == "wallet" else Order.PaymentStatus.PENDING,
        subtotal=totals["subtotal"],
        delivery_fee=totals["delivery_fee"],
        packaging_charge=totals["packaging_charge"],
        tax_amount=totals["tax_amount"],
        platform_fee=totals["platform_fee"],
        discount=totals["discount"],
        wallet_used=totals["wallet_used"],
        tip=totals["tip"],
        total=totals["total"],
        coupon=coupon,
        instructions=instructions or cart.instructions,
        eta_minutes=eta,
        scheduled_for=scheduled_for,
        no_cutlery=cart.no_cutlery,
        contactless=cart.contactless,
        delivery_otp=str(int(timezone.now().timestamp()) % 10000).zfill(4),
    )

    for item in cart.items.select_related("menu_item", "variant").prefetch_related("addons"):
        OrderItem.objects.create(
            order=order,
            menu_item=item.menu_item,
            name=item.menu_item.name,
            variant_name=item.variant.name if item.variant else "",
            addons=[{"id": a.id, "name": a.name, "price": str(a.price)} for a in item.addons.all()],
            unit_price=money(item.unit_price),
            quantity=item.quantity,
            total=money(item.line_total),
            is_veg=item.menu_item.is_veg,
            image=item.menu_item.display_image[:200] if item.menu_item.display_image else "",
        )
        item.menu_item.order_count += item.quantity
        item.menu_item.save(update_fields=["order_count"])

    if coupon:
        CouponRedemption.objects.create(
            coupon=coupon, user=user, order=order,
            discount_amount=totals["discount"],
        )
    if totals["wallet_used"] > 0 or payment_method == "wallet":
        debit = totals["total"] if payment_method == "wallet" else totals["wallet_used"]
        user.wallet_balance = max(Decimal("0"), user.wallet_balance - debit)
        user.save(update_fields=["wallet_balance"])

    user.loyalty_points += int(totals["total"] // 10)
    user.save(update_fields=["loyalty_points"])

    restaurant.order_count += 1
    restaurant.save(update_fields=["order_count"])

    OrderStatusLog.objects.create(order=order, status=Order.Status.PLACED, note="Order placed")

    # cart is consumed
    cart.items.all().delete()
    cart.restaurant = None
    cart.coupon = None
    cart.tip = 0
    cart.instructions = ""
    cart.save()

    from notifications.services import notify
    from orders.tasks import schedule_rider_assignment

    notify(
        user,
        "Order placed 🎉",
        f"{restaurant.name} has received your order #{order.order_number}.",
        {"order_id": order.id, "type": "order"},
    )
    notify(
        restaurant.owner,
        "New order received",
        f"Order #{order.order_number} · {order.items_count} items · ₹{order.total}",
        {"order_id": order.id, "type": "order"},
    )
    schedule_rider_assignment(order)
    return order


def cancel_order(order, reason="", actor=None, refund=True):
    if not order.can_cancel:
        raise CartError("This order can no longer be cancelled. Please contact support.")
    order.cancelled_reason = reason[:255]
    order.set_status(Order.Status.CANCELLED, note=reason or "Cancelled", actor=actor)

    if refund:
        if order.payment_status == Order.PaymentStatus.PAID or order.wallet_used > 0:
            order.user.wallet_balance += order.total
            order.user.save(update_fields=["wallet_balance"])
            order.payment_status = Order.PaymentStatus.REFUNDED
            order.save(update_fields=["payment_status"])

    from notifications.services import notify

    notify(order.user, "Order cancelled",
           f"Order #{order.order_number} was cancelled. Refund (if any) is credited to your wallet.",
           {"order_id": order.id, "type": "order"})
    return order
