from django.conf import settings
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel


class DeliveryPartner(TimeStampedModel):
    class Vehicle(models.TextChoices):
        BIKE = "bike", "Bike"
        SCOOTER = "scooter", "Scooter"
        CYCLE = "cycle", "Cycle"
        EV = "ev", "Electric vehicle"

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                                related_name="delivery_profile")
    vehicle_type = models.CharField(max_length=10, choices=Vehicle.choices, default=Vehicle.BIKE)
    vehicle_number = models.CharField(max_length=20, blank=True)
    license_number = models.CharField(max_length=30, blank=True)
    city = models.CharField(max_length=80, default="Patna")
    current_latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    current_longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    is_available = models.BooleanField(default=True)
    is_active = models.BooleanField(default=True)
    is_verified = models.BooleanField(default=False)
    rating = models.DecimalField(max_digits=3, decimal_places=1, default=4.5)
    total_deliveries = models.PositiveIntegerField(default=0)
    earnings = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    last_location_at = models.DateTimeField(null=True, blank=True)

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return f"{self.user.name} · {self.get_vehicle_type_display()}"

    def assign(self, order):
        from orders.models import Order

        order.rider = self
        order.save(update_fields=["rider"])
        self.is_available = False
        self.save(update_fields=["is_available"])
        if order.status == Order.Status.PLACED:
            order.set_status(Order.Status.ACCEPTED, note=f"Rider {self.user.name} assigned")
        else:
            # keep the current stage (ready/preparing) and only log the assignment
            from orders.models import OrderStatusLog

            order.status_logs.create(
                status=order.status, note=f"Rider {self.user.name} assigned"
            )
        from notifications.services import notify

        notify(order.user, "Rider assigned",
               f"{self.user.name} will deliver your order #{order.order_number}.",
               {"order_id": order.id, "type": "delivery"})
        return order

    def complete(self, order):
        self.is_available = True
        self.total_deliveries += 1
        self.earnings += order.delivery_fee + order.tip
        self.save(update_fields=["is_available", "total_deliveries", "earnings"])

    def update_location(self, lat, lng):
        self.current_latitude = lat
        self.current_longitude = lng
        self.last_location_at = timezone.now()
        self.save(update_fields=["current_latitude", "current_longitude", "last_location_at"])


class OrderTrackPoint(models.Model):
    """GPS breadcrumbs stored per order for the live map trail."""

    order = models.ForeignKey("orders.Order", on_delete=models.CASCADE, related_name="track_points")
    rider = models.ForeignKey(DeliveryPartner, on_delete=models.CASCADE, related_name="track_points")
    latitude = models.DecimalField(max_digits=9, decimal_places=6)
    longitude = models.DecimalField(max_digits=9, decimal_places=6)
    recorded_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("-recorded_at",)

    def __str__(self):
        return f"{self.order.order_number} @ {self.latitude},{self.longitude}"


class DeliveryPayout(TimeStampedModel):
    partner = models.ForeignKey(DeliveryPartner, on_delete=models.CASCADE, related_name="payouts")
    order = models.OneToOneField("orders.Order", on_delete=models.CASCADE, related_name="payout")
    amount = models.DecimalField(max_digits=8, decimal_places=2)
    is_paid = models.BooleanField(default=False)

    def __str__(self):
        return f"{self.partner} · ₹{self.amount}"
