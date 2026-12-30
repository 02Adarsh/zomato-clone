from django.core.validators import MinValueValidator
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel
from core.utils import unique_code


class CouponQuerySet(models.QuerySet):
    def active(self):
        now = timezone.now()
        return self.filter(
            is_active=True,
            valid_from__lte=now,
            valid_to__gte=now,
        )


class Coupon(TimeStampedModel):
    class DiscountType(models.TextChoices):
        PERCENT = "percent", "Percentage"
        FLAT = "flat", "Flat amount"
        FREE_DELIVERY = "free_delivery", "Free delivery"

    code = models.CharField(max_length=24, unique=True, db_index=True)
    title = models.CharField(max_length=140)
    description = models.CharField(max_length=255, blank=True)
    discount_type = models.CharField(max_length=16, choices=DiscountType.choices,
                                     default=DiscountType.PERCENT)
    value = models.DecimalField(max_digits=8, decimal_places=2,
                               validators=[MinValueValidator(0)],
                               help_text="Percent (e.g. 50) or flat rupees")
    max_discount = models.DecimalField(max_digits=8, decimal_places=2, null=True, blank=True)
    min_order = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    restaurant = models.ForeignKey(
        "restaurants.Restaurant", null=True, blank=True, on_delete=models.CASCADE,
        related_name="coupons", help_text="Blank = platform-wide",
    )
    first_order_only = models.BooleanField(default=False)
    is_promoted = models.BooleanField(default=True, help_text="Show on the home banner")
    banner_color = models.CharField(max_length=20, default="#E23744")
    valid_from = models.DateTimeField(default=timezone.now)
    valid_to = models.DateTimeField()
    usage_limit = models.PositiveIntegerField(null=True, blank=True, help_text="Total redemptions")
    per_user_limit = models.PositiveSmallIntegerField(default=1)
    is_active = models.BooleanField(default=True)

    objects = CouponQuerySet.as_manager()

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return f"{self.code} — {self.title}"

    def save(self, *args, **kwargs):
        self.code = (self.code or unique_code(length=6)).upper().strip()
        super().save(*args, **kwargs)

    @property
    def headline(self):
        if self.discount_type == self.DiscountType.PERCENT:
            text = f"{int(self.value)}% OFF"
            if self.max_discount:
                text += f" up to ₹{int(self.max_discount)}"
        elif self.discount_type == self.DiscountType.FLAT:
            text = f"₹{int(self.value)} OFF"
        else:
            text = "FREE DELIVERY"
        if self.min_order:
            text += f" above ₹{int(self.min_order)}"
        return text

    # ------------------------------------------------------------ validation
    def validate_for(self, user, subtotal, restaurant=None, delivery_fee=0):
        """Return (discount_amount, delivery_discount, error_message)."""
        now = timezone.now()
        if not self.is_active:
            return 0, 0, "This coupon is no longer active."
        if not (self.valid_from <= now <= self.valid_to):
            return 0, 0, "This coupon has expired."
        if restaurant and self.restaurant_id and self.restaurant_id != restaurant.id:
            return 0, 0, "This coupon is not valid for the selected restaurant."
        if subtotal < self.min_order:
            return 0, 0, f"Add items worth ₹{int(self.min_order - subtotal)} more to use this coupon."
        if self.usage_limit and self.redemptions.count() >= self.usage_limit:
            return 0, 0, "This coupon has been fully redeemed."
        if user and user.is_authenticated:
            used = self.redemptions.filter(user=user).count()
            if used >= self.per_user_limit:
                return 0, 0, "You have already used this coupon."
            if self.first_order_only:
                from orders.models import Order

                if Order.objects.filter(user=user).exclude(status="cancelled").exists():
                    return 0, 0, "This coupon is valid on your first order only."

        if self.discount_type == self.DiscountType.FLAT:
            return min(float(self.value), float(subtotal)), 0, None
        if self.discount_type == self.DiscountType.FREE_DELIVERY:
            return 0, float(delivery_fee), None
        discount = float(subtotal) * float(self.value) / 100
        if self.max_discount:
            discount = min(discount, float(self.max_discount))
        return round(discount, 2), 0, None


class CouponRedemption(models.Model):
    coupon = models.ForeignKey(Coupon, on_delete=models.CASCADE, related_name="redemptions")
    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="coupon_redemptions")
    order = models.ForeignKey("orders.Order", on_delete=models.CASCADE, related_name="redemptions",
                              null=True, blank=True)
    discount_amount = models.DecimalField(max_digits=8, decimal_places=2, default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("-created_at",)

    def __str__(self):
        return f"{self.coupon.code} used by {self.user.phone}"


class Offer(TimeStampedModel):
    """Home-screen marketing banner (carousel) independent of coupons."""

    class Placement(models.TextChoices):
        HOME_HERO = "home_hero", "Home hero"
        HOME_STRIP = "home_strip", "Home strip"
        RESTAURANT = "restaurant", "Restaurant page"

    title = models.CharField(max_length=140)
    subtitle = models.CharField(max_length=200, blank=True)
    image = models.ImageField(upload_to="offers/", blank=True, null=True)
    image_url = models.URLField(blank=True)
    image_credit = models.CharField(max_length=255, blank=True)
    background_color = models.CharField(max_length=20, default="#E23744")
    text_color = models.CharField(max_length=20, default="#FFFFFF")
    placement = models.CharField(max_length=20, choices=Placement.choices,
                                 default=Placement.HOME_HERO)
    coupon = models.ForeignKey(Coupon, null=True, blank=True, on_delete=models.SET_NULL,
                               related_name="offers")
    cta_label = models.CharField(max_length=40, blank=True)
    deep_link = models.CharField(max_length=255, blank=True, help_text="e.g. /restaurant/spicy-bites")
    position = models.PositiveSmallIntegerField(default=0)
    is_active = models.BooleanField(default=True)
    starts_at = models.DateTimeField(default=timezone.now)
    ends_at = models.DateTimeField(null=True, blank=True)

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return self.title
