"""Growth surfaces that sit on top of the food-delivery core.

Everything here mirrors a live Zomato capability:

* ``MembershipPlan`` / ``Membership``      — Zomato Gold subscription
* ``MealPlan`` / ``MealPlanSubscription``  — healthy meal subscriptions
* ``DishCollection``                      — "What's on your mind", budget & healthy rails
* ``TableBooking``                        — dine-out table reservations
* ``GiftCard``                            — Zomato Gift
* ``SupportTicket`` / ``SupportMessage``   — 24x7 chat support
"""
from datetime import date, timedelta
from decimal import Decimal

from django.conf import settings
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel
from core.utils import unique_code


# --------------------------------------------------------------------------- Gold
class MembershipPlan(TimeStampedModel):
    """A subscription tier — Gold is the flagship, others exist for cohorts."""

    class Tier(models.TextChoices):
        GOLD = "gold", "Zomato Gold"
        SILVER = "silver", "Silver"
        PLATINUM = "platinum", "Platinum"

    code = models.SlugField(max_length=40, unique=True)
    name = models.CharField(max_length=80)
    tier = models.CharField(max_length=16, choices=Tier.choices, default=Tier.GOLD)
    tagline = models.CharField(max_length=160, blank=True)
    price = models.DecimalField(max_digits=8, decimal_places=2)
    duration_days = models.PositiveSmallIntegerField(default=90)
    free_delivery_above = models.DecimalField(
        max_digits=8, decimal_places=2, default=99,
        help_text="Order value above which delivery is free for members",
    )
    partner_discount_percent = models.DecimalField(
        max_digits=5, decimal_places=2, default=30,
        help_text="Extra member-only discount at partner restaurants",
    )
    partner_discount_cap = models.DecimalField(max_digits=8, decimal_places=2, default=150)
    priority_delivery = models.BooleanField(default=True)
    surge_waived = models.BooleanField(default=True)
    no_delay_guarantee = models.BooleanField(default=True)
    benefits = models.JSONField(default=list, blank=True, help_text="Bullet list shown in app")
    badge_color = models.CharField(max_length=20, default="#C8A246")
    is_active = models.BooleanField(default=True)

    class Meta(TimeStampedModel.Meta):
        ordering = ("price",)

    def __str__(self):
        return f"{self.name} ({self.duration_days}d)"


class Membership(TimeStampedModel):
    class Status(models.TextChoices):
        ACTIVE = "active", "Active"
        EXPIRED = "expired", "Expired"
        CANCELLED = "cancelled", "Cancelled"

    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="memberships")
    plan = models.ForeignKey(MembershipPlan, on_delete=models.PROTECT, related_name="memberships")
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.ACTIVE)
    started_at = models.DateTimeField(default=timezone.now)
    expires_at = models.DateTimeField()
    auto_renew = models.BooleanField(default=True)
    amount_paid = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    orders_saved = models.PositiveIntegerField(default=0)
    total_saved = models.DecimalField(max_digits=10, decimal_places=2, default=0)

    class Meta(TimeStampedModel.Meta):
        ordering = ("-started_at",)

    def __str__(self):
        return f"{self.user.phone} · {self.plan.name} · {self.status}"

    @property
    def is_live(self):
        return self.status == self.Status.ACTIVE and self.expires_at > timezone.now()

    @property
    def days_left(self):
        return max(0, (self.expires_at - timezone.now()).days)


def active_membership(user):
    """Return the user's live membership, expiring stale rows on the way out."""
    if not user or not getattr(user, "is_authenticated", False):
        return None
    membership = (
        Membership.objects.select_related("plan")
        .filter(user=user, status=Membership.Status.ACTIVE)
        .order_by("-expires_at")
        .first()
    )
    if not membership:
        return None
    if membership.expires_at <= timezone.now():
        membership.status = Membership.Status.EXPIRED
        membership.save(update_fields=["status"])
        return None
    return membership


# ---------------------------------------------------------------------- meal plans
class MealPlan(TimeStampedModel):
    """Healthy subscription box: N days x M meals, delivered daily."""

    code = models.SlugField(max_length=40, unique=True)
    name = models.CharField(max_length=90)
    description = models.CharField(max_length=240, blank=True)
    days = models.PositiveSmallIntegerField(default=5)
    meals_per_day = models.PositiveSmallIntegerField(default=2)
    price_per_meal = models.DecimalField(max_digits=8, decimal_places=2, default=250)
    calories_per_day = models.PositiveIntegerField(default=1400)
    tags = models.JSONField(default=list, blank=True)
    image = models.ImageField(upload_to="mealplans/", blank=True, null=True)
    image_credit = models.CharField(max_length=255, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta(TimeStampedModel.Meta):
        ordering = ("days", "price_per_meal")

    def __str__(self):
        return f"{self.name} ({self.days}d)"


class MealPlanSubscription(TimeStampedModel):
    class Status(models.TextChoices):
        ACTIVE = "active", "Active"
        PAUSED = "paused", "Paused"
        COMPLETED = "completed", "Completed"
        CANCELLED = "cancelled", "Cancelled"

    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="meal_subscriptions")
    plan = models.ForeignKey(MealPlan, on_delete=models.PROTECT, related_name="subscriptions")
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.ACTIVE)
    started_on = models.DateField(default=date.today)
    ends_on = models.DateField()
    meals_remaining = models.PositiveSmallIntegerField(default=0)
    preference = models.CharField(max_length=60, blank=True, help_text="veg / high-protein / jain ...")
    amount_paid = models.DecimalField(max_digits=9, decimal_places=2, default=0)

    class Meta(TimeStampedModel.Meta):
        ordering = ("-started_on",)

    def __str__(self):
        return f"{self.user.phone} · {self.plan.name}"


# --------------------------------------------------------------------- discovery
class DishCollection(TimeStampedModel):
    """A curated rail of dishes — powers "What's on your mind" and friends."""

    class Kind(models.TextChoices):
        MIND = "mind", "What's on your mind"
        HEALTHY = "healthy", "Healthy picks"
        BUDGET = "budget", "Meals under ₹250"
        TRENDING = "trending", "Trending now"

    slug = models.SlugField(max_length=60, unique=True)
    title = models.CharField(max_length=80)
    subtitle = models.CharField(max_length=160, blank=True)
    kind = models.CharField(max_length=16, choices=Kind.choices, default=Kind.MIND)
    image = models.ImageField(upload_to="collections/", blank=True, null=True)
    image_credit = models.CharField(max_length=255, blank=True)
    items = models.ManyToManyField("restaurants.MenuItem", related_name="collections", blank=True)
    position = models.PositiveSmallIntegerField(default=0)
    is_active = models.BooleanField(default=True)

    class Meta(TimeStampedModel.Meta):
        ordering = ("position", "title")

    def __str__(self):
        return f"{self.title} [{self.kind}]"


# ------------------------------------------------------------------------ dining
class TableBooking(TimeStampedModel):
    class Status(models.TextChoices):
        PENDING = "pending", "Pending confirmation"
        CONFIRMED = "confirmed", "Confirmed"
        SEATED = "seated", "Seated"
        CANCELLED = "cancelled", "Cancelled"
        NO_SHOW = "no_show", "No show"

    OCCASIONS = (
        ("casual", "Casual dining"),
        ("birthday", "Birthday"),
        ("anniversary", "Anniversary"),
        ("business", "Business meal"),
        ("date", "Date night"),
    )

    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="table_bookings")
    restaurant = models.ForeignKey("restaurants.Restaurant", on_delete=models.CASCADE,
                                   related_name="table_bookings")
    booking_date = models.DateField()
    slot = models.CharField(max_length=10, help_text="HH:MM 24h")
    guests = models.PositiveSmallIntegerField(default=2)
    occasion = models.CharField(max_length=20, choices=OCCASIONS, default="casual")
    notes = models.CharField(max_length=240, blank=True)
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.PENDING)
    confirmation_code = models.CharField(max_length=10, blank=True)
    covers_charge = models.DecimalField(max_digits=8, decimal_places=2, default=0,
                                        help_text="Booking fee / per-head deposit")

    class Meta(TimeStampedModel.Meta):
        ordering = ("-booking_date", "-slot")
        constraints = [
            # Only *live* reservations block a re-booking: a guest who cancels
            # must be able to book the same slot again.
            models.UniqueConstraint(
                fields=("restaurant", "booking_date", "slot", "user"),
                condition=~models.Q(status="cancelled"),
                name="unique_live_slot_per_user",
            )
        ]

    def save(self, *args, **kwargs):
        if not self.confirmation_code:
            self.confirmation_code = unique_code(length=6).upper()
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.restaurant.name} · {self.booking_date} {self.slot} · {self.guests}p"

    @staticmethod
    def slots_for(day):
        """30-minute slots between 12:00 and 23:00 (last seating 22:30)."""
        slots = []
        start = 12 * 60
        end = 22 * 60 + 30
        while start <= end:
            slots.append(f"{start // 60:02d}:{start % 60:02d}")
            start += 30
        return slots


# --------------------------------------------------------------------- gift cards
def default_gift_expiry():
    """Gift cards stay valid for a year."""
    return date.today() + timedelta(days=365)


class GiftCard(TimeStampedModel):
    """Zomato Gift — a prepaid balance the recipient can spend on orders."""

    class Status(models.TextChoices):
        ACTIVE = "active", "Active"
        REDEEMED = "redeemed", "Redeemed"
        EXPIRED = "expired", "Expired"
        CANCELLED = "cancelled", "Cancelled"

    code = models.CharField(max_length=16, unique=True, db_index=True)
    purchaser = models.ForeignKey("accounts.User", on_delete=models.SET_NULL, null=True, blank=True,
                                  related_name="gift_cards_bought")
    recipient_phone = models.CharField(max_length=15, blank=True)
    recipient_name = models.CharField(max_length=80, blank=True)
    message = models.CharField(max_length=200, blank=True)
    amount = models.DecimalField(max_digits=9, decimal_places=2)
    balance = models.DecimalField(max_digits=9, decimal_places=2)
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.ACTIVE)
    expires_on = models.DateField(default=default_gift_expiry)
    redeemed_by = models.ForeignKey("accounts.User", on_delete=models.SET_NULL, null=True, blank=True,
                                    related_name="gift_cards_used")

    class Meta(TimeStampedModel.Meta):
        ordering = ("-created_at",)

    def save(self, *args, **kwargs):
        if not self.code:
            self.code = f"GIFT{unique_code(length=8).upper()}"
        if self.balance is None:
            self.balance = self.amount
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.code} · ₹{self.balance}"

    @property
    def is_usable(self):
        return (
            self.status == self.Status.ACTIVE
            and self.balance > 0
            and self.expires_on >= date.today()
        )


# ------------------------------------------------------------------------ support
class SupportTicket(TimeStampedModel):
    class Status(models.TextChoices):
        OPEN = "open", "Open"
        PENDING = "pending", "Waiting on you"
        RESOLVED = "resolved", "Resolved"
        CLOSED = "closed", "Closed"

    class Category(models.TextChoices):
        ORDER = "order", "Order issue"
        PAYMENT = "payment", "Payment / refund"
        DELIVERY = "delivery", "Delivery partner"
        QUALITY = "quality", "Food quality"
        ACCOUNT = "account", "Account & Gold"
        OTHER = "other", "Something else"

    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="support_tickets")
    order = models.ForeignKey("orders.Order", on_delete=models.SET_NULL, null=True, blank=True,
                              related_name="tickets")
    subject = models.CharField(max_length=140)
    category = models.CharField(max_length=16, choices=Category.choices, default=Category.ORDER)
    status = models.CharField(max_length=12, choices=Status.choices, default=Status.OPEN)
    resolution = models.CharField(max_length=240, blank=True)

    class Meta(TimeStampedModel.Meta):
        ordering = ("-created_at",)

    def __str__(self):
        return f"#{self.id} {self.subject}"


class SupportMessage(TimeStampedModel):
    ticket = models.ForeignKey(SupportTicket, on_delete=models.CASCADE, related_name="messages")
    body = models.TextField()
    is_agent = models.BooleanField(default=False)
    author_name = models.CharField(max_length=60, blank=True)

    class Meta(TimeStampedModel.Meta):
        ordering = ("created_at",)

    def __str__(self):
        return f"{'Agent' if self.is_agent else 'User'}: {self.body[:40]}"
