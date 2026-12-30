from django.conf import settings
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel
from core.utils import unique_code


class Cart(TimeStampedModel):
    """One live cart per user, locked to a single restaurant (like Zomato)."""

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="cart"
    )
    restaurant = models.ForeignKey(
        "restaurants.Restaurant", null=True, blank=True, on_delete=models.SET_NULL,
        related_name="carts",
    )
    coupon = models.ForeignKey(
        "promotions.Coupon", null=True, blank=True, on_delete=models.SET_NULL
    )
    tip = models.DecimalField(max_digits=7, decimal_places=2, default=0)
    instructions = models.CharField(max_length=255, blank=True)
    no_cutlery = models.BooleanField(default=False, help_text="Plastic-free: skip cutlery")
    contactless = models.BooleanField(default=False, help_text="Leave at door")
    scheduled_for = models.DateTimeField(null=True, blank=True)
    no_cutlery = models.BooleanField(default=False)
    contactless = models.BooleanField(default=False)

    def __str__(self):
        return f"Cart<{self.user.phone}>"

    @property
    def item_count(self):
        return sum(item.quantity for item in self.items.all())

    @property
    def subtotal(self):
        return sum(item.line_total for item in self.items.all())


class CartItem(TimeStampedModel):
    cart = models.ForeignKey(Cart, on_delete=models.CASCADE, related_name="items")
    menu_item = models.ForeignKey("restaurants.MenuItem", on_delete=models.CASCADE)
    variant = models.ForeignKey("restaurants.ItemVariant", null=True, blank=True,
                                on_delete=models.SET_NULL)
    addons = models.ManyToManyField("restaurants.AddOn", blank=True)
    quantity = models.PositiveSmallIntegerField(default=1)
    notes = models.CharField(max_length=200, blank=True)

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return f"{self.quantity} × {self.menu_item.name}"

    @property
    def unit_price(self):
        price = self.variant.price if self.variant else self.menu_item.price
        return price + sum(a.price for a in self.addons.all())

    @property
    def line_total(self):
        return self.unit_price * self.quantity

    @property
    def addon_ids(self):
        return sorted(self.addons.values_list("id", flat=True))


class Order(TimeStampedModel):
    class Status(models.TextChoices):
        PLACED = "placed", "Placed"
        ACCEPTED = "accepted", "Accepted by restaurant"
        PREPARING = "preparing", "Preparing"
        READY = "ready", "Ready for pickup"
        PICKED_UP = "picked_up", "Picked up by rider"
        OUT_FOR_DELIVERY = "out_for_delivery", "Out for delivery"
        DELIVERED = "delivered", "Delivered"
        CANCELLED = "cancelled", "Cancelled"
        REFUNDED = "refunded", "Refunded"

    class PaymentMethod(models.TextChoices):
        COD = "cod", "Cash on delivery"
        UPI = "upi", "UPI"
        CARD = "card", "Credit / Debit card"
        NETBANKING = "netbanking", "Net banking"
        WALLET = "wallet", "Wallet"

    class PaymentStatus(models.TextChoices):
        PENDING = "pending", "Pending"
        PAID = "paid", "Paid"
        FAILED = "failed", "Failed"
        REFUNDED = "refunded", "Refunded"

    ACTIVE_STATUSES = ["placed", "accepted", "preparing", "ready", "picked_up", "out_for_delivery"]
    CANCELLABLE_STATUSES = ["placed", "accepted", "preparing"]

    order_number = models.CharField(max_length=20, unique=True, editable=False)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="orders")
    restaurant = models.ForeignKey("restaurants.Restaurant", on_delete=models.PROTECT,
                                   related_name="orders")

    # delivery address snapshot — orders must survive address edits/deletes
    address = models.ForeignKey("accounts.Address", null=True, blank=True, on_delete=models.SET_NULL)
    delivery_name = models.CharField(max_length=120, blank=True)
    delivery_phone = models.CharField(max_length=15, blank=True)
    delivery_address = models.TextField(blank=True)
    delivery_latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    delivery_longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)

    status = models.CharField(max_length=20, choices=Status.choices, default=Status.PLACED, db_index=True)
    payment_method = models.CharField(max_length=12, choices=PaymentMethod.choices, default=PaymentMethod.COD)
    payment_status = models.CharField(max_length=12, choices=PaymentStatus.choices, default=PaymentStatus.PENDING)

    # money
    subtotal = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    delivery_fee = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    packaging_charge = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    tax_amount = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    platform_fee = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    discount = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    wallet_used = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    tip = models.DecimalField(max_digits=7, decimal_places=2, default=0)
    total = models.DecimalField(max_digits=10, decimal_places=2, default=0)

    coupon = models.ForeignKey("promotions.Coupon", null=True, blank=True, on_delete=models.SET_NULL)
    instructions = models.CharField(max_length=255, blank=True)
    delivery_otp = models.CharField(max_length=6, blank=True)
    rider = models.ForeignKey("delivery.DeliveryPartner", null=True, blank=True,
                              on_delete=models.SET_NULL, related_name="orders")

    # timestamps
    placed_at = models.DateTimeField(default=timezone.now, db_index=True)
    accepted_at = models.DateTimeField(null=True, blank=True)
    picked_up_at = models.DateTimeField(null=True, blank=True)
    delivered_at = models.DateTimeField(null=True, blank=True)
    cancelled_at = models.DateTimeField(null=True, blank=True)
    cancelled_reason = models.CharField(max_length=255, blank=True)
    is_hidden = models.BooleanField(default=False)
    eta_minutes = models.PositiveSmallIntegerField(default=35)
    scheduled_for = models.DateTimeField(null=True, blank=True)
    no_cutlery = models.BooleanField(default=False)
    contactless = models.BooleanField(default=False)

    class Meta(TimeStampedModel.Meta):
        indexes = [
            models.Index(fields=["user", "-placed_at"]),
            models.Index(fields=["restaurant", "status"]),
            models.Index(fields=["status", "-placed_at"]),
        ]

    def __str__(self):
        return f"#{self.order_number} · {self.restaurant.name}"

    def save(self, *args, **kwargs):
        if not self.order_number:
            self.order_number = unique_code(prefix="ZC", length=8)
            while Order.objects.filter(order_number=self.order_number).exists():
                self.order_number = unique_code(prefix="ZC", length=8)
        super().save(*args, **kwargs)

    # ------------------------------------------------------------- helpers
    @property
    def is_active(self):
        return self.status in self.ACTIVE_STATUSES

    @property
    def can_cancel(self):
        return self.status in self.CANCELLABLE_STATUSES

    @property
    def items_count(self):
        return sum(item.quantity for item in self.items.all())

    def status_label(self):
        return self.get_status_display()

    def set_status(self, status, note="", actor=None):
        self.status = status
        now = timezone.now()
        if status == self.Status.ACCEPTED:
            self.accepted_at = now
        elif status == self.Status.PICKED_UP:
            self.picked_up_at = now
        elif status == self.Status.DELIVERED:
            self.delivered_at = now
            self.payment_status = (
                self.PaymentStatus.PAID
                if self.payment_method != self.PaymentMethod.COD
                else self.PaymentStatus.PAID
            )
        elif status == self.Status.CANCELLED:
            self.cancelled_at = now
        self.save()
        OrderStatusLog.objects.create(
            order=self, status=status, note=note,
            actor=actor if actor and actor.is_authenticated else None,
        )
        self._notify_stage(note)
        return self

    STAGE_PUSH = {
        "accepted": ("Order accepted ✅", "{r} accepted your order. The kitchen will start shortly."),
        "preparing": ("Your food is being prepared 👨‍🍳", "{r} is cooking your order. #{num}"),
        "ready": ("Order ready 🛍️", "#{num} is ready — a delivery partner is on the way to pick it up."),
        "picked_up": ("Picked up 🛵", "{rider} has picked up your order. #{num}"),
        "out_for_delivery": ("Arriving at your door 🚀", "#{num} is on the way! Open live tracking to follow it."),
        "delivered": ("Delivered 🍽️", "#{num} delivered. How was your food? Please rate the order."),
        "cancelled": ("Order cancelled", "#{num} was cancelled. Any refund will be credited to your wallet."),
    }

    def _notify_stage(self, note=""):
        """In-app notification + system push on every visible stage change."""
        entry = self.STAGE_PUSH.get(self.status)
        if not entry:
            return
        try:
            from notifications.services import notify

            restaurant = self.restaurant.name if self.restaurant_id else "Restaurant"
            rider = self.rider.user.name if self.rider_id and self.rider else "Rider"
            title, body = entry
            body = body.format(r=restaurant, rider=rider, num=self.order_number)
            notify(
                self.user, title, body,
                {
                    "order_id": self.id,
                    "order_number": self.order_number,
                    "status": self.status,
                    "type": "order" if self.status != "out_for_delivery" else "delivery",
                },
                type="delivery" if self.status in ("picked_up", "out_for_delivery") else "order",
            )
        except Exception:  # pragma: no cover - notifications must never break flow
            import logging

            logging.getLogger(__name__).exception("stage notify failed for order %s", self.pk)


class OrderItem(models.Model):
    order = models.ForeignKey(Order, on_delete=models.CASCADE, related_name="items")
    menu_item = models.ForeignKey("restaurants.MenuItem", null=True, blank=True,
                                  on_delete=models.SET_NULL)
    name = models.CharField(max_length=140)
    variant_name = models.CharField(max_length=60, blank=True)
    addons = models.JSONField(default=list, blank=True)
    unit_price = models.DecimalField(max_digits=8, decimal_places=2)
    quantity = models.PositiveSmallIntegerField(default=1)
    total = models.DecimalField(max_digits=10, decimal_places=2)
    is_veg = models.BooleanField(default=True)
    image = models.URLField(blank=True)

    class Meta:
        ordering = ("id",)

    def __str__(self):
        return f"{self.quantity} × {self.name}"


class OrderStatusLog(models.Model):
    order = models.ForeignKey(Order, on_delete=models.CASCADE, related_name="status_logs")
    status = models.CharField(max_length=20, choices=Order.Status.choices)
    note = models.CharField(max_length=255, blank=True)
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, blank=True,
                              on_delete=models.SET_NULL)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("created_at",)

    def __str__(self):
        return f"{self.order.order_number} → {self.status}"
