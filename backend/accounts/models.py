from datetime import timedelta

from django.contrib.auth.models import AbstractBaseUser, PermissionsMixin
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel
from core.utils import generate_otp, unique_code

from .managers import UserManager


class User(AbstractBaseUser, PermissionsMixin):
    """One account table for customers, restaurant owners, riders and admins."""

    class Role(models.TextChoices):
        CUSTOMER = "customer", "Customer"
        RESTAURANT = "restaurant", "Restaurant Partner"
        DELIVERY = "delivery", "Delivery Partner"
        ADMIN = "admin", "Administrator"

    # Phone is optional so a real email-only account does not need a fake number.
    # Existing phone-based development accounts remain valid.
    phone = models.CharField(
        max_length=15, unique=True, db_index=True, null=True, blank=True
    )
    email = models.EmailField(blank=True, null=True, unique=True)
    name = models.CharField(max_length=120, blank=True)
    avatar = models.ImageField(upload_to="avatars/", blank=True, null=True)
    role = models.CharField(max_length=20, choices=Role.choices, default=Role.CUSTOMER)
    is_phone_verified = models.BooleanField(default=False)
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(default=timezone.now, editable=False)
    wallet_balance = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    referral_code = models.CharField(max_length=12, unique=True, blank=True, null=True)
    referred_by = models.ForeignKey(
        "self", null=True, blank=True, on_delete=models.SET_NULL, related_name="referrals"
    )
    loyalty_points = models.PositiveIntegerField(default=0)
    referral_bonus = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    fcm_token = models.CharField(max_length=255, blank=True)
    last_seen = models.DateTimeField(null=True, blank=True)

    objects = UserManager()

    # Email is the Django login identifier. Phone remains available for legacy
    # phone-based records and delivery addresses, but is not required.
    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = ["name"]

    class Meta:
        ordering = ("-date_joined",)

    def save(self, *args, **kwargs):
        if self.phone:
            self.phone = "".join(ch for ch in str(self.phone) if ch.isdigit())[-10:]
        else:
            self.phone = None
        if self.email:
            self.email = str(self.email).strip().lower()
        else:
            self.email = None
        if not self.referral_code:
            self.referral_code = unique_code(length=7)
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.name or 'User'} ({self.phone or self.email or 'no contact'})"

    @property
    def first_name_display(self):
        return (self.name or "").split(" ")[0]

    @property
    def is_customer(self):
        return self.role == self.Role.CUSTOMER

    @property
    def is_restaurant_owner(self):
        return self.role == self.Role.RESTAURANT

    @property
    def is_delivery_partner(self):
        return self.role == self.Role.DELIVERY


class OTP(models.Model):
    """Short-lived one-time password for mobile login / verification."""

    class Purpose(models.TextChoices):
        LOGIN = "login", "Login"
        SIGNUP = "signup", "Signup"
        VERIFY_PHONE = "verify_phone", "Verify phone"
        RESET = "reset", "Reset password"
        ORDER = "order", "Order confirmation"

    phone = models.CharField(max_length=15, db_index=True)
    code = models.CharField(max_length=8)
    purpose = models.CharField(max_length=20, choices=Purpose.choices, default=Purpose.LOGIN)
    is_used = models.BooleanField(default=False)
    attempts = models.PositiveSmallIntegerField(default=0)
    expires_at = models.DateTimeField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("-created_at",)
        indexes = [models.Index(fields=["phone", "purpose", "is_used"])]

    def __str__(self):
        return f"OTP {self.code} for {self.phone}"

    @classmethod
    def issue(cls, phone, purpose=Purpose.LOGIN, ttl=300):
        cls.objects.filter(phone=phone, purpose=purpose, is_used=False).update(is_used=True)
        from django.conf import settings

        return cls.objects.create(
            phone=phone,
            code=generate_otp(settings.OTP_LENGTH),
            purpose=purpose,
            expires_at=timezone.now() + timedelta(seconds=ttl),
        )

    @property
    def is_valid(self):
        return not self.is_used and self.expires_at > timezone.now() and self.attempts < 5


class EmailOTP(models.Model):
    """One-time password sent to an email address (Gmail / email login)."""

    class Purpose(models.TextChoices):
        LOGIN = "login", "Login"
        SIGNUP = "signup", "Signup"
        VERIFY_EMAIL = "verify_email", "Verify email"
        RESET = "reset", "Reset password"

    email = models.EmailField(db_index=True)
    code = models.CharField(max_length=8)
    purpose = models.CharField(max_length=20, choices=Purpose.choices, default=Purpose.LOGIN)
    is_used = models.BooleanField(default=False)
    attempts = models.PositiveSmallIntegerField(default=0)
    expires_at = models.DateTimeField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ("-created_at",)
        indexes = [models.Index(fields=["email", "purpose", "is_used"])]

    def __str__(self):
        return f"Email OTP {self.code} for {self.email}"

    @classmethod
    def issue(cls, email, purpose=Purpose.LOGIN, ttl=300):
        email = str(email).strip().lower()
        cls.objects.filter(email=email, purpose=purpose, is_used=False).update(is_used=True)
        from django.conf import settings

        return cls.objects.create(
            email=email,
            code=generate_otp(settings.OTP_LENGTH),
            purpose=purpose,
            expires_at=timezone.now() + timedelta(seconds=ttl),
        )

    @classmethod
    def match(cls, email, code, purpose=Purpose.LOGIN):
        """Validate without consuming — used when more details are still needed."""
        email = str(email).strip().lower()
        otp = (
            cls.objects.filter(email=email, purpose=purpose, is_used=False)
            .order_by("-created_at")
            .first()
        )
        if not otp or not otp.is_valid:
            return None
        if str(otp.code) != str(code).strip():
            otp.attempts += 1
            otp.save(update_fields=["attempts"])
            return None
        return otp

    def consume(self):
        self.is_used = True
        self.save(update_fields=["is_used"])

    @classmethod
    def verify(cls, email, code, purpose=Purpose.LOGIN):
        """Return a valid, unconsumed OTP for this email/code or None."""
        email = str(email).strip().lower()
        otp = (
            cls.objects.filter(email=email, purpose=purpose, is_used=False)
            .order_by("-created_at")
            .first()
        )
        if not otp:
            return None
        if not otp.is_valid:
            return None
        if str(otp.code) != str(code).strip():
            otp.attempts += 1
            otp.save(update_fields=["attempts"])
            return None
        otp.is_used = True
        otp.save(update_fields=["is_used"])
        return otp

    @property
    def is_valid(self):
        return not self.is_used and self.expires_at > timezone.now() and self.attempts < 5


class Address(TimeStampedModel):
    """Saved delivery address (Swiggy/Zomato style label + map pin)."""

    class Label(models.TextChoices):
        HOME = "home", "Home"
        WORK = "work", "Work"
        OTHER = "other", "Other"

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="addresses")
    label = models.CharField(max_length=10, choices=Label.choices, default=Label.HOME)
    receiver_name = models.CharField(max_length=120, blank=True)
    receiver_phone = models.CharField(max_length=15, blank=True)
    line1 = models.CharField(max_length=255, help_text="Flat / House no / Building")
    line2 = models.CharField(max_length=255, blank=True, help_text="Street / Area / Landmark")
    city = models.CharField(max_length=80, default="Patna")
    state = models.CharField(max_length=80, default="Bihar")
    pincode = models.CharField(max_length=10, blank=True)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    is_default = models.BooleanField(default=False)

    class Meta(TimeStampedModel.Meta):
        pass

    def __str__(self):
        return f"{self.get_label_display()} - {self.line1}, {self.city}"

    @property
    def full_address(self):
        parts = [self.line1, self.line2, self.city, self.state, self.pincode]
        return ", ".join([p for p in parts if p])

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)
        if self.is_default:
            Address.objects.filter(user=self.user).exclude(pk=self.pk).update(is_default=False)
        elif not Address.objects.filter(user=self.user, is_default=True).exists():
            Address.objects.filter(pk=self.pk).update(is_default=True)


class Favorite(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="favorites")
    restaurant = models.ForeignKey(
        "restaurants.Restaurant", on_delete=models.CASCADE, related_name="favorited_by"
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = ("user", "restaurant")
        ordering = ("-created_at",)

    def __str__(self):
        return f"{self.user.phone} ♥ {self.restaurant.name}"
