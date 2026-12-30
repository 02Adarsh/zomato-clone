import uuid

from django.db import models

from core.models import TimeStampedModel


class Payment(TimeStampedModel):
    class Gateway(models.TextChoices):
        MOCK = "mock", "Mock gateway (dev)"
        RAZORPAY = "razorpay", "Razorpay"
        STRIPE = "stripe", "Stripe"
        COD = "cod", "Cash on delivery"
        WALLET = "wallet", "Wallet"

    class Status(models.TextChoices):
        CREATED = "created", "Created"
        AUTHORIZED = "authorized", "Authorized"
        CAPTURED = "captured", "Captured"
        FAILED = "failed", "Failed"
        REFUNDED = "refunded", "Refunded"

    order = models.ForeignKey("orders.Order", on_delete=models.CASCADE, related_name="payments")
    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="payments")
    gateway = models.CharField(max_length=20, choices=Gateway.choices, default=Gateway.MOCK)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.CREATED)
    amount = models.DecimalField(max_digits=10, decimal_places=2)
    currency = models.CharField(max_length=8, default="INR")
    transaction_id = models.CharField(max_length=64, unique=True, blank=True)
    gateway_order_id = models.CharField(max_length=64, blank=True)
    gateway_response = models.JSONField(default=dict, blank=True)
    failure_reason = models.CharField(max_length=255, blank=True)

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return f"{self.gateway} {self.status} ₹{self.amount} · {self.order.order_number}"

    def save(self, *args, **kwargs):
        if not self.transaction_id:
            self.transaction_id = f"TXN{uuid.uuid4().hex[:16].upper()}"
        super().save(*args, **kwargs)
