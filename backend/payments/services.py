"""Gateway abstraction. `mock` works offline; razorpay/stripe are wired but
need real keys in .env — swap the provider without touching order code."""
import hashlib
import hmac
import logging

from django.conf import settings
from django.utils import timezone

from orders.models import Order

from .models import Payment

logger = logging.getLogger(__name__)


def create_payment(order: Order) -> dict:
    """Create a pending payment record and return client-side payload."""
    gateway = Payment.Gateway.COD if order.payment_method == "cod" else Payment.Gateway(settings.PAYMENT_GATEWAY)

    if order.payment_method == "cod":
        payment = Payment.objects.create(
            order=order, user=order.user, gateway=gateway, amount=order.total,
            status=Payment.Status.CREATED,
        )
        return {"gateway": gateway, "payment_id": payment.id, "amount": str(payment.amount),
                "message": "Pay in cash when your order arrives."}

    if order.payment_method == "wallet":
        payment = Payment.objects.create(
            order=order, user=order.user, gateway=Payment.Gateway.WALLET, amount=order.total,
            status=Payment.Status.CAPTURED,
        )
        order.payment_status = Order.PaymentStatus.PAID
        order.save(update_fields=["payment_status"])
        return {"gateway": "wallet", "payment_id": payment.id, "amount": str(payment.amount),
                "status": "captured"}

    payment = Payment.objects.create(
        order=order, user=order.user, gateway=gateway, amount=order.total,
        status=Payment.Status.CREATED,
    )

    if gateway == Payment.Gateway.RAZORPAY and settings.RAZORPAY_KEY_ID:
        payload = {
            "gateway": "razorpay",
            "key_id": settings.RAZORPAY_KEY_ID,
            "payment_id": payment.id,
            "amount": str(payment.amount),
            "amount_paise": int(payment.amount * 100),
            "currency": "INR",
            "order_number": order.order_number,
            "description": f"Order #{order.order_number} · {order.restaurant.name}",
            "prefill": {"name": order.user.name, "contact": order.user.phone or order.user.email or "",
                        "email": order.user.email or ""},
        }
        payment.gateway_order_id = f"order_{payment.transaction_id}"
        payment.save(update_fields=["gateway_order_id"])
        return payload

    # mock gateway: client calls /payments/{id}/confirm/ to simulate success
    return {
        "gateway": "mock",
        "payment_id": payment.id,
        "transaction_id": payment.transaction_id,
        "amount": str(payment.amount),
        "currency": "INR",
        "message": "Mock gateway — call /api/v1/payments/{id}/confirm/ to complete the payment.",
    }


def confirm_payment(payment: Payment, success=True, gateway_response=None):
    if payment.status == Payment.Status.CAPTURED:
        return payment
    if success:
        payment.status = Payment.Status.CAPTURED
        payment.gateway_response = gateway_response or {"status": "success", "method": payment.gateway}
        payment.order.payment_status = Order.PaymentStatus.PAID
        payment.order.save(update_fields=["payment_status"])
        from notifications.services import notify

        notify(payment.user, "Payment successful",
               f"₹{payment.amount} paid for order #{payment.order.order_number}.",
               {"order_id": payment.order_id, "type": "payment"})
    else:
        payment.status = Payment.Status.FAILED
        payment.failure_reason = (gateway_response or {}).get("reason", "Payment failed")
        payment.order.payment_status = Order.PaymentStatus.FAILED
        payment.order.save(update_fields=["payment_status"])
    payment.save()
    return payment


def verify_razorpay_signature(order_id, payment_id, signature):
    expected = hmac.new(
        settings.RAZORPAY_KEY_SECRET.encode(),
        f"{order_id}|{payment_id}".encode(),
        hashlib.sha256,
    ).hexdigest()
    return hmac.compare_digest(expected, signature or "")


def refund_payment(payment: Payment, amount=None):
    amount = amount or payment.amount
    payment.status = Payment.Status.REFUNDED
    payment.gateway_response = {**(payment.gateway_response or {}), "refund": {
        "amount": str(amount), "at": timezone.now().isoformat()}}
    payment.save()
    payment.order.payment_status = Order.PaymentStatus.REFUNDED
    payment.order.save(update_fields=["payment_status"])
    payment.user.wallet_balance += amount
    payment.user.save(update_fields=["wallet_balance"])
    return payment


def payment_methods():
    return [
        {"key": "cod", "label": "Cash on Delivery", "icon": "cash", "enabled": True},
        {"key": "upi", "label": "UPI", "icon": "upi", "enabled": True,
         "note": "GPay, PhonePe, Paytm"},
        {"key": "card", "label": "Credit / Debit Card", "icon": "card", "enabled": True},
        {"key": "netbanking", "label": "Net Banking", "icon": "bank", "enabled": True},
        {"key": "wallet", "label": "Wallet", "icon": "wallet", "enabled": True},
    ]
