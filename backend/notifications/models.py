from django.conf import settings
from django.db import models

from core.models import TimeStampedModel


class Notification(TimeStampedModel):
    class Type(models.TextChoices):
        ORDER = "order", "Order"
        OFFER = "offer", "Offer"
        PAYMENT = "payment", "Payment"
        DELIVERY = "delivery", "Delivery"
        PICKUP = "pickup", "Pickup"
        SYSTEM = "system", "System"

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                             related_name="notifications")
    title = models.CharField(max_length=140)
    body = models.TextField(blank=True)
    type = models.CharField(max_length=20, choices=Type.choices, default=Type.SYSTEM)
    data = models.JSONField(default=dict, blank=True)
    image_url = models.URLField(blank=True)
    is_read = models.BooleanField(default=False)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta(TimeStampedModel.Meta):
        indexes = [models.Index(fields=["user", "is_read"])]

    def __str__(self):
        return f"{self.title} → {self.user.phone}"
