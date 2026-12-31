from django.db.models import Count, Sum
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import Address
from core.permissions import IsDeliveryPartner, IsRestaurantOwner
from promotions.models import Coupon

from .models import Cart, CartItem, Order
from .serializers import (
    AddToCartSerializer,
    CancelOrderSerializer,
    CartItemSerializer,
    CartSerializer,
    OrderDetailSerializer,
    OrderSerializer,
    PlaceOrderSerializer,
    UpdateCartItemSerializer,
)
from .services import CartError, calculate_totals, cancel_order, get_cart, place_order


def _review_stats(restaurant):
    from django.db.models import Avg, Count

    from reviews.models import Review

    agg = Review.objects.filter(restaurant=restaurant, is_hidden=False).aggregate(
        avg=Avg("rating"), count=Count("id"), delivery=Avg("delivery_rating")
    )
    return {
        "average": round(float(agg["avg"] or 0), 2),
        "count": agg["count"],
        "delivery_average": round(float(agg["delivery"] or 0), 2),
    }


class CartView(APIView):
    """Everything the cart screen needs: items, bill preview and coupon state."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        cart = get_cart(request.user)
        return Response(CartSerializer(cart, context={"request": request}).data)

    def delete(self, request):
        cart = get_cart(request.user)
        cart.items.all().delete()
        cart.restaurant = None
        cart.coupon = None
        cart.save()
        return Response(CartSerializer(cart, context={"request": request}).data)


class CartItemsView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = AddToCartSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        menu_item = data["menu_item"]
        restaurant = menu_item.restaurant

        if not menu_item.is_available:
            return Response({"detail": "This item is currently unavailable."},
                            status=status.HTTP_400_BAD_REQUEST)

        cart = get_cart(request.user)
        replacing = False
        if cart.restaurant_id and cart.restaurant_id != restaurant.id and cart.items.exists():
            if not request.data.get("replace"):
                return Response(
                    {
                        "detail": f"Your cart contains items from {cart.restaurant.name}. "
                                  "Do you want to discard them and add this item?",
                        "code": "cart_conflict",
                        "current_restaurant": {
                            "id": cart.restaurant.id,
                            "name": cart.restaurant.name,
                        },
                    },
                    status=status.HTTP_409_CONFLICT,
                )
            replacing = True
            cart.items.all().delete()
            cart.coupon = None

        cart.restaurant = restaurant
        cart.save(update_fields=["restaurant", "coupon"] if replacing else ["restaurant"])
        variant = data.get("variant")
        addons = data.get("addons") or []
        quantity = data.get("quantity", 1)

        addon_ids = sorted(a.id for a in addons)
        existing = None
        for item in cart.items.filter(menu_item=menu_item, variant=variant):
            if sorted(item.addon_ids) == addon_ids:
                existing = item
                break

        if existing:
            existing.quantity = min(30, existing.quantity + quantity)
            existing.notes = data.get("notes", existing.notes)
            existing.save()
        else:
            item = CartItem.objects.create(
                cart=cart, menu_item=menu_item, variant=variant,
                quantity=quantity, notes=data.get("notes", ""),
            )
            if addons:
                item.addons.set(addons)

        cart.refresh_from_db()
        return Response(
            {"message": f"{menu_item.name} added to cart.",
             "cart": CartSerializer(cart, context={"request": request}).data},
            status=status.HTTP_201_CREATED,
        )


class CartItemDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def patch(self, request, pk):
        item = get_object_or_404(CartItem, pk=pk, cart__user=request.user)
        serializer = UpdateCartItemSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        quantity = serializer.validated_data["quantity"]
        if quantity == 0:
            item.delete()
        else:
            item.quantity = quantity
            item.save(update_fields=["quantity"])
        cart = get_cart(request.user)
        if not cart.items.exists():
            cart.restaurant = None
            cart.coupon = None
            cart.save()
        return Response(CartSerializer(cart, context={"request": request}).data)

    def delete(self, request, pk):
        item = get_object_or_404(CartItem, pk=pk, cart__user=request.user)
        item.delete()
        cart = get_cart(request.user)
        if not cart.items.exists():
            cart.restaurant = None
            cart.coupon = None
            cart.save()
        return Response(CartSerializer(cart, context={"request": request}).data)


class CartCouponView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        code = (request.data.get("code") or "").upper().strip()
        cart = get_cart(request.user)
        coupon = Coupon.objects.filter(code=code).first()
        if not coupon:
            return Response({"detail": "Invalid coupon code."}, status=status.HTTP_404_NOT_FOUND)
        totals = calculate_totals(cart, coupon=coupon)
        if totals["coupon_error"]:
            return Response({"detail": totals["coupon_error"]}, status=status.HTTP_400_BAD_REQUEST)
        cart.coupon = coupon
        cart.save(update_fields=["coupon"])
        return Response({"message": coupon.headline + " applied",
                         "cart": CartSerializer(cart, context={"request": request}).data})

    def delete(self, request):
        cart = get_cart(request.user)
        cart.coupon = None
        cart.save(update_fields=["coupon"])
        return Response(CartSerializer(cart, context={"request": request}).data)


class CartPreferencesView(APIView):
    """Tip, cooking/delivery instructions and wallet usage on the cart."""

    permission_classes = [IsAuthenticated]

    def patch(self, request):
        cart = get_cart(request.user)
        if "tip" in request.data:
            cart.tip = request.data["tip"] or 0
        if "instructions" in request.data:
            cart.instructions = (request.data["instructions"] or "")[:255]
        if "no_cutlery" in request.data:
            cart.no_cutlery = bool(request.data["no_cutlery"])
        if "contactless" in request.data:
            cart.contactless = bool(request.data["contactless"])
        if "scheduled_for" in request.data:
            value = request.data["scheduled_for"]
            if value in (None, ""):
                cart.scheduled_for = None
            else:
                from django.utils.dateparse import parse_datetime

                cart.scheduled_for = parse_datetime(str(value))
        cart.save()
        return Response(CartSerializer(cart, context={"request": request}).data)


class OrderViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    serializer_class = OrderSerializer

    def get_queryset(self):
        user = self.request.user
        qs = Order.objects.select_related("restaurant", "rider__user").prefetch_related("items")
        if user.is_staff or user.role == "admin":
            return qs
        if user.role == "restaurant":
            return qs.filter(restaurant__owner=user)
        if user.role == "delivery":
            return qs.filter(rider__user=user)
        return qs.filter(user=user, is_hidden=False)

    def get_serializer_class(self):
        if self.action == "retrieve":
            return OrderDetailSerializer
        return OrderSerializer

    def create(self, request):
        serializer = PlaceOrderSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        address = Address.objects.get(pk=data["address"], user=request.user)
        try:
            order = place_order(
                user=request.user,
                address=address,
                payment_method=data["payment_method"],
                coupon_code=data.get("coupon_code"),
                wallet_used=data.get("wallet_used", 0),
                tip=data.get("tip", 0),
                instructions=data.get("instructions", ""),
                scheduled_for=data.get("scheduled_for"),
            )
        except CartError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)

        payload = {
            "message": "Order placed successfully.",
            "order": OrderDetailSerializer(order, context={"request": request}).data,
        }
        if order.payment_method != Order.PaymentMethod.COD:
            from payments.services import create_payment

            payload["payment"] = create_payment(order)
        return Response(payload, status=status.HTTP_201_CREATED)

    @action(detail=False, methods=["get"])
    def active(self, request):
        """Live orders shown on the 'track order' banner of the home screen."""
        orders = self.get_queryset().filter(status__in=Order.ACTIVE_STATUSES).order_by("-placed_at")
        return Response(OrderSerializer(orders, many=True, context={"request": request}).data)

    @action(detail=False, methods=["get"])
    def history(self, request):
        orders = self.get_queryset().exclude(status__in=Order.ACTIVE_STATUSES)
        page = self.paginate_queryset(orders)
        serializer = self.get_serializer(page, many=True)
        return self.get_paginated_response(serializer.data)

    @action(detail=False, methods=["get"])
    def summary(self, request):
        orders = self.get_queryset().exclude(status="cancelled")
        agg = orders.aggregate(total=Sum("total"), count=Count("id"))
        return Response(
            {
                "total_orders": agg["count"] or 0,
                "total_spent": str(agg["total"] or 0),
                "active_orders": self.get_queryset().filter(status__in=Order.ACTIVE_STATUSES).count(),
                "loyalty_points": request.user.loyalty_points,
            }
        )

    def retrieve(self, request, *args, **kwargs):
        order = self.get_object()
        data = OrderDetailSerializer(order, context={"request": request}).data
        if order.user != request.user and not request.user.is_staff:
            data.pop("delivery_otp", None)
        return Response(data)

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        order = self.get_object()
        if order.user != request.user and not request.user.is_staff:
            return Response({"detail": "You cannot cancel this order."}, status=status.HTTP_403_FORBIDDEN)
        serializer = CancelOrderSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            cancel_order(order, serializer.validated_data.get("reason", ""), actor=request.user)
        except CartError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"])
    def reorder(self, request, pk=None):
        """Rebuild the cart from a past order in one tap."""
        order = self.get_object()
        cart = get_cart(request.user)
        cart.items.all().delete()
        cart.restaurant = order.restaurant
        cart.coupon = None
        cart.save()
        added, skipped = 0, []
        for item in order.items.all():
            if item.menu_item and item.menu_item.is_available:
                CartItem.objects.create(
                    cart=cart, menu_item=item.menu_item, quantity=item.quantity,
                    variant=item.menu_item.variants.filter(name=item.variant_name).first()
                    if item.variant_name else None,
                )
                added += 1
            else:
                skipped.append(item.name)
        return Response(
            {
                "message": f"{added} item(s) added back to your cart.",
                "unavailable": skipped,
                "cart": CartSerializer(cart, context={"request": request}).data,
            }
        )

    @action(detail=True, methods=["get"])
    def track(self, request, pk=None):
        """Live tracking payload: status timeline, ETA and rider position."""
        order = self.get_object()
        logs = order.status_logs.all()
        progress_map = {
            "placed": 10, "accepted": 25, "preparing": 45, "ready": 60,
            "picked_up": 75, "out_for_delivery": 88, "delivered": 100, "cancelled": 0,
        }
        rider_data = None
        if order.rider:
            rider_data = {
                "name": order.rider.user.name,
                "phone": order.rider.user.phone or "",
                "vehicle": f"{order.rider.vehicle_type} · {order.rider.vehicle_number}",
                "rating": str(order.rider.rating),
                "latitude": order.rider.current_latitude,
                "longitude": order.rider.current_longitude,
                "updated_at": order.rider.last_location_at,
            }
        return Response(
            {
                "order_number": order.order_number,
                "status": order.status,
                "status_label": order.get_status_display(),
                "progress": progress_map.get(order.status, 0),
                "eta_minutes": max(0, order.eta_minutes - int(
                    (timezone.now() - order.placed_at).total_seconds() // 60
                )) if order.is_active else 0,
                "is_active": order.is_active,
                "timeline": [
                    {"status": log.status, "label": log.get_status_display(),
                     "note": log.note, "at": log.created_at}
                    for log in logs
                ],
                "rider": rider_data,
                "track_points": [
                    {
                        "latitude": float(point.latitude),
                        "longitude": float(point.longitude),
                        "at": point.recorded_at,
                    }
                    for point in order.track_points.order_by("-recorded_at")[:60]
                ],
                "restaurant": {
                    "name": order.restaurant.name,
                    "locality": order.restaurant.locality,
                    "latitude": order.restaurant.latitude,
                    "longitude": order.restaurant.longitude,
                },
                "delivery": {
                    "address": order.delivery_address,
                    "latitude": order.delivery_latitude,
                    "longitude": order.delivery_longitude,
                    "otp": order.delivery_otp if order.user == request.user else None,
                },
            }
        )

    def destroy(self, request, *args, **kwargs):
        """Hide a past order from the customer's history (soft delete)."""
        order = self.get_object()
        if order.user_id != request.user.id and not request.user.is_staff:
            return Response({"detail": "You can only delete your own orders."},
                            status=status.HTTP_403_FORBIDDEN)
        if order.status not in ("delivered", "cancelled", "refunded"):
            return Response({"detail": "Live orders cannot be deleted."},
                            status=status.HTTP_400_BAD_REQUEST)
        order.is_hidden = True
        order.save(update_fields=["is_hidden"])
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(detail=False, methods=["get"], permission_classes=[IsRestaurantOwner])
    def partner_summary(self, request):
        """Analytics for the restaurant's own dashboard (Insights tab)."""
        from datetime import timedelta

        from django.db.models import Avg, Count, Sum
        from django.db.models.functions import TruncHour

        from orders.models import Order, OrderItem

        restaurant = getattr(request.user, "restaurants", None)
        restaurant = restaurant.first() if restaurant is not None else None
        if restaurant is None:
            return Response({"detail": "No restaurant linked to this account."},
                            status=status.HTTP_404_NOT_FOUND)

        now = timezone.now()
        base = Order.objects.filter(restaurant=restaurant).exclude(status__in=["cancelled", "refunded"])
        today = base.filter(placed_at__date=now.date())
        week = base.filter(placed_at__gte=now - timedelta(days=7))
        month = base.filter(placed_at__gte=now - timedelta(days=30))

        def money(qs):
            return float(qs.aggregate(total=Sum("total"))["total"] or 0)

        hourly = [
            {"hour": row["hour"].hour, "orders": row["orders"], "revenue": float(row["revenue"] or 0)}
            for row in today.annotate(hour=TruncHour("placed_at"))
            .values("hour")
            .annotate(orders=Count("id"), revenue=Sum("total"))
            .order_by("hour")
        ]

        top_items = (
            OrderItem.objects.filter(order__in=month)
            .values("name")
            .annotate(qty=Sum("quantity"), revenue=Sum("total"))
            .order_by("-qty")[:6]
        )

        pending = base.filter(status__in=["placed", "accepted", "preparing", "ready"]).count()
        return Response(
            {
                "restaurant": {"id": restaurant.id, "name": restaurant.name,
                               "rating": str(restaurant.rating), "is_open": restaurant.is_open},
                "today": {
                    "orders": today.count(),
                    "revenue": money(today),
                    "avg_order_value": round(money(today) / today.count(), 2) if today.count() else 0,
                    "delivered": today.filter(status="delivered").count(),
                    "cancelled": Order.objects.filter(
                        restaurant=restaurant, placed_at__date=now.date(), status="cancelled").count(),
                },
                "week": {"orders": week.count(), "revenue": money(week)},
                "month": {"orders": month.count(), "revenue": money(month)},
                "pending_orders": pending,
                "hourly": hourly,
                "top_items": [
                    {"name": row["name"], "qty": row["qty"], "revenue": float(row["revenue"] or 0)}
                    for row in top_items
                ],
                "ratings": _review_stats(restaurant),
                "avg_delivery_minutes": round(
                    (
                        base.filter(delivered_at__isnull=False)
                        .aggregate(m=Avg("eta_minutes"))["m"]
                        or 0
                    ),
                    1,
                ),
            }
        )

    # ------------------------------------------------ restaurant partner flow
    @action(detail=True, methods=["post"], permission_classes=[IsRestaurantOwner])
    def accept(self, request, pk=None):
        order = self.get_object()
        order.set_status(Order.Status.ACCEPTED, note="Accepted by restaurant", actor=request.user)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsRestaurantOwner])
    def reject(self, request, pk=None):
        order = self.get_object()
        reason = request.data.get("reason", "Restaurant is unable to fulfil this order")
        cancel_order(order, reason, actor=request.user)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsRestaurantOwner])
    def preparing(self, request, pk=None):
        order = self.get_object()
        order.set_status(Order.Status.PREPARING, note="Kitchen started preparing", actor=request.user)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsRestaurantOwner])
    def ready(self, request, pk=None):
        order = self.get_object()
        order.set_status(Order.Status.READY, note="Food is ready for pickup", actor=request.user)
        from delivery.services import broadcast_to_riders

        broadcast_to_riders(order)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    # ------------------------------------------------------ delivery partner
    @action(detail=True, methods=["post"], permission_classes=[IsDeliveryPartner])
    def assign_rider(self, request, pk=None):
        from delivery.models import DeliveryPartner

        order = self.get_object()
        rider = DeliveryPartner.objects.filter(user=request.user).first()
        if not rider:
            return Response({"detail": "Delivery profile missing."}, status=status.HTTP_404_NOT_FOUND)
        rider.assign(order)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsRestaurantOwner])
    def assign_rider_for_restaurant(self, request, pk=None):
        """Restaurant side "Assign rider" — picks the best available delivery partner.

        Body: {"rider": <id>} (optional). Without it the highest rated free rider
        is picked so the demo flow works with one tap.
        """
        from delivery.models import DeliveryPartner

        order = self.get_object()
        if order.status not in ("ready", "accepted", "preparing", "placed"):
            return Response({"detail": "Order is not ready for rider assignment."},
                            status=status.HTTP_400_BAD_REQUEST)
        rider = None
        rider_id = request.data.get("rider")
        if rider_id:
            rider = DeliveryPartner.objects.filter(pk=rider_id, is_active=True).first()
        if rider is None:
            rider = (
                DeliveryPartner.objects.filter(is_active=True, is_available=True)
                .order_by("-rating", "id")
                .first()
                or DeliveryPartner.objects.filter(is_active=True).order_by("-rating", "id").first()
            )
        if rider is None:
            return Response({"detail": "No delivery partner available right now."},
                            status=status.HTTP_404_NOT_FOUND)
        rider.assign(order)
        order.refresh_from_db()
        data = OrderDetailSerializer(order, context={"request": request}).data
        data["assigned_rider"] = {"id": rider.id, "name": rider.user.name,
                                  "phone": rider.user.phone or ""}
        return Response(data)

    @action(detail=True, methods=["post"], permission_classes=[IsDeliveryPartner])
    def picked_up(self, request, pk=None):
        order = self.get_object()
        order.set_status(Order.Status.PICKED_UP, note="Picked up from restaurant", actor=request.user)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsDeliveryPartner])
    def out_for_delivery(self, request, pk=None):
        order = self.get_object()
        order.set_status(Order.Status.OUT_FOR_DELIVERY, note="On the way to you", actor=request.user)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsDeliveryPartner])
    def verify_delivery_otp(self, request, pk=None):
        """Rider types the OTP shown on the customer's app to close the delivery."""
        order = self.get_object()
        otp = str(request.data.get("otp", "")).strip()
        if not otp:
            return Response({"detail": "OTP is required."}, status=status.HTTP_400_BAD_REQUEST)
        if otp != str(order.delivery_otp):
            return Response({"detail": "Wrong OTP. Please ask the customer again."},
                            status=status.HTTP_400_BAD_REQUEST)
        order.set_status(Order.Status.DELIVERED, note="Delivered · OTP verified", actor=request.user)
        if order.rider:
            order.rider.complete(order)
        return Response(OrderDetailSerializer(order, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsDeliveryPartner])
    def delivered(self, request, pk=None):
        order = self.get_object()
        otp = str(request.data.get("otp", ""))
        if order.delivery_otp and otp and otp != order.delivery_otp:
            return Response({"detail": "Incorrect delivery OTP."}, status=status.HTTP_400_BAD_REQUEST)
        order.set_status(Order.Status.DELIVERED, note="Delivered", actor=request.user)
        if order.rider:
            order.rider.complete(order)
        from notifications.services import notify

        notify(order.user, "Order delivered 🍽️",
               f"Enjoy your meal from {order.restaurant.name}. Rate your experience!",
               {"order_id": order.id, "type": "order"})
        return Response(OrderDetailSerializer(order, context={"request": request}).data)
