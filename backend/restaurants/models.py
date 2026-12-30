from datetime import time

from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils import timezone
from django.utils.text import slugify

from core.models import TimeStampedModel
from core.utils import haversine_km, unique_code


class Cuisine(TimeStampedModel):
    name = models.CharField(max_length=60, unique=True)
    slug = models.SlugField(max_length=70, unique=True, blank=True)
    image = models.ImageField(upload_to="cuisines/", blank=True, null=True)
    image_credit = models.CharField(max_length=255, blank=True,
                                    help_text="Photographer / licence for the photo")
    emoji = models.CharField(max_length=8, blank=True, help_text="Fallback icon for the app")
    is_popular = models.BooleanField(default=False)

    class Meta:
        ordering = ("name",)
        verbose_name_plural = "Cuisines"

    def save(self, *args, **kwargs):
        if not self.slug:
            self.slug = slugify(self.name)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


class Restaurant(TimeStampedModel):
    class VegType(models.TextChoices):
        VEG = "veg", "Pure Veg"
        NON_VEG = "non_veg", "Non Veg"
        BOTH = "both", "Veg & Non Veg"

    owner = models.ForeignKey(
        "accounts.User", on_delete=models.CASCADE, related_name="restaurants",
        limit_choices_to={"role__in": ["restaurant", "admin"]},
    )
    name = models.CharField(max_length=140)
    slug = models.SlugField(max_length=180, unique=True, blank=True)
    description = models.TextField(blank=True)
    cuisines = models.ManyToManyField(Cuisine, related_name="restaurants")
    veg_type = models.CharField(max_length=10, choices=VegType.choices, default=VegType.BOTH)

    # location
    line1 = models.CharField(max_length=255, blank=True)
    locality = models.CharField(max_length=120, help_text="Area shown on the card, e.g. Boring Road")
    city = models.CharField(max_length=80, default="Patna", db_index=True)
    state = models.CharField(max_length=80, default="Bihar")
    pincode = models.CharField(max_length=10, blank=True)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, default=None, null=True, blank=True)

    # presentation
    cover_image = models.ImageField(upload_to="restaurants/", blank=True, null=True)
    cover_image_url = models.URLField(blank=True, help_text="Remote image fallback")
    image_credit = models.CharField(max_length=255, blank=True)
    health_tags = models.CharField(
        max_length=120, blank=True,
        help_text="Comma separated: high-protein, low-cal, gluten-free ...",
    )
    logo = models.ImageField(upload_to="restaurants/logos/", blank=True, null=True)
    is_promoted = models.BooleanField(default=False)

    # commercial
    price_for_two = models.DecimalField(max_digits=8, decimal_places=2, default=500)
    delivery_fee = models.DecimalField(max_digits=6, decimal_places=2, default=29)
    min_order = models.DecimalField(max_digits=6, decimal_places=2, default=99)
    packaging_charge = models.DecimalField(max_digits=6, decimal_places=2, default=20)
    commission_percent = models.DecimalField(max_digits=4, decimal_places=2, default=18)

    # operations
    opening_time = models.TimeField(default=time(9, 0))
    closing_time = models.TimeField(default=time(23, 0))
    is_open = models.BooleanField(default=True, help_text="Manual open/close switch")
    is_active = models.BooleanField(default=True, help_text="Listed on the platform")
    is_verified = models.BooleanField(default=True)
    accepts_online_payment = models.BooleanField(default=True)
    delivery_radius_km = models.DecimalField(max_digits=5, decimal_places=2, default=10)
    accepts_bookings = models.BooleanField(
        default=True, help_text="Dine-out table reservations enabled (District-style)"
    )

    # cached aggregates (denormalised for fast feeds)
    rating = models.DecimalField(max_digits=3, decimal_places=1, default=0)
    rating_count = models.PositiveIntegerField(default=0)
    order_count = models.PositiveIntegerField(default=0)
    avg_prep_minutes = models.PositiveSmallIntegerField(default=20)

    class Meta:
        ordering = ("-is_promoted", "-rating", "name")
        indexes = [
            models.Index(fields=["city", "is_active"]),
            models.Index(fields=["-rating"]),
        ]

    def save(self, *args, **kwargs):
        if not self.slug:
            base = slugify(self.name)[:150] or "restaurant"
            slug = base
            while Restaurant.objects.filter(slug=slug).exclude(pk=self.pk).exists():
                slug = f"{base}-{unique_code(length=4).lower()}"
            self.slug = slug
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.name} ({self.locality})"

    # ---------------------------------------------------------------- helpers
    @property
    def is_currently_open(self):
        if not (self.is_open and self.is_active):
            return False
        now = timezone.localtime().time()
        if self.opening_time <= self.closing_time:
            return self.opening_time <= now <= self.closing_time
        return now >= self.opening_time or now <= self.closing_time  # overnight

    @property
    def timing_label(self):
        return f"{self.opening_time.strftime('%I:%M %p')} – {self.closing_time.strftime('%I:%M %p')}"

    @property
    def image(self):
        if self.cover_image:
            return self.cover_image.url
        return self.cover_image_url or ""

    @property
    def delivery_time_label(self):
        return f"{self.avg_prep_minutes + 10}-{self.avg_prep_minutes + 20} mins"

    def distance_from(self, lat, lng):
        return haversine_km(lat, lng, self.latitude, self.longitude)

    def recalculate_rating(self):
        from django.db.models import Avg, Count

        stats = self.reviews.filter(is_hidden=False).aggregate(avg=Avg("rating"), n=Count("id"))
        self.rating = round(stats["avg"] or 0, 1)
        self.rating_count = stats["n"] or 0
        self.save(update_fields=["rating", "rating_count"])


class RestaurantImage(TimeStampedModel):
    restaurant = models.ForeignKey(Restaurant, on_delete=models.CASCADE, related_name="gallery")
    image = models.ImageField(upload_to="restaurants/gallery/")
    caption = models.CharField(max_length=140, blank=True)
    position = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ("position",)

    def __str__(self):
        return f"{self.restaurant.name} image {self.pk}"


class MenuCategory(TimeStampedModel):
    """A section of the menu (Recommended, Starters, Biryani, Desserts ...)."""

    restaurant = models.ForeignKey(Restaurant, on_delete=models.CASCADE, related_name="menu_categories")
    name = models.CharField(max_length=100)
    position = models.PositiveSmallIntegerField(default=0)
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ("position", "name")
        unique_together = ("restaurant", "name")
        verbose_name_plural = "Menu categories"

    def __str__(self):
        return f"{self.restaurant.name} · {self.name}"


class MenuItem(TimeStampedModel):
    restaurant = models.ForeignKey(Restaurant, on_delete=models.CASCADE, related_name="menu_items")
    category = models.ForeignKey(
        MenuCategory, on_delete=models.SET_NULL, null=True, blank=True, related_name="items"
    )
    name = models.CharField(max_length=140)
    description = models.TextField(blank=True)
    image = models.ImageField(upload_to="menu/", blank=True, null=True)
    image_url = models.URLField(blank=True)
    image_credit = models.CharField(max_length=255, blank=True)
    health_tags = models.CharField(
        max_length=120, blank=True,
        help_text="Comma separated: high-protein, low-cal, gluten-free ...",
    )
    price = models.DecimalField(max_digits=8, decimal_places=2)
    mrp = models.DecimalField(max_digits=8, decimal_places=2, null=True, blank=True,
                              help_text="Strike-through price for discounts")
    is_veg = models.BooleanField(default=True)
    is_available = models.BooleanField(default=True)
    is_bestseller = models.BooleanField(default=False)
    is_recommended = models.BooleanField(default=False)
    serves = models.CharField(max_length=40, blank=True, help_text="e.g. Serves 2")
    calories = models.PositiveIntegerField(null=True, blank=True)
    spice_level = models.PositiveSmallIntegerField(
        default=1, validators=[MinValueValidator(1), MaxValueValidator(3)]
    )
    prep_minutes = models.PositiveSmallIntegerField(default=15)
    order_count = models.PositiveIntegerField(default=0)
    position = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ("position", "-is_recommended", "name")
        indexes = [models.Index(fields=["restaurant", "is_available"])]

    def __str__(self):
        return f"{self.name} @ {self.restaurant.name}"

    @property
    def discount_percent(self):
        if self.mrp and self.mrp > self.price:
            return int(round((self.mrp - self.price) / self.mrp * 100))
        return 0

    @property
    def display_image(self):
        if self.image:
            return self.image.url
        return self.image_url or ""


class ItemVariant(TimeStampedModel):
    """Size/portion option: Half / Full / Family Pack."""

    menu_item = models.ForeignKey(MenuItem, on_delete=models.CASCADE, related_name="variants")
    name = models.CharField(max_length=60)
    price = models.DecimalField(max_digits=8, decimal_places=2)
    is_default = models.BooleanField(default=False)

    class Meta:
        ordering = ("price",)

    def __str__(self):
        return f"{self.menu_item.name} · {self.name}"


class AddOn(TimeStampedModel):
    """Paid extras: extra cheese, raita, cold drink."""

    menu_item = models.ForeignKey(MenuItem, on_delete=models.CASCADE, related_name="addons")
    name = models.CharField(max_length=60)
    price = models.DecimalField(max_digits=8, decimal_places=2)
    is_veg = models.BooleanField(default=True)

    class Meta:
        ordering = ("price",)

    def __str__(self):
        return f"{self.menu_item.name} + {self.name}"
