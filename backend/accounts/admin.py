from django import forms
from django.conf import settings
from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin
from django.contrib.auth.forms import UserChangeForm, UserCreationForm

from .models import Address, Favorite, OTP, User


class EmailUserCreationForm(UserCreationForm):
    """Admin form for both legacy phone users and email-only users."""

    class Meta:
        model = User
        fields = ("email", "phone", "name", "role")

    def clean_email(self):
        email = self.cleaned_data.get("email")
        if not email:
            return email
        email = str(email).strip().lower()
        if User.objects.filter(email__iexact=email).exclude(pk=self.instance.pk).exists():
            raise forms.ValidationError("A user with this email already exists.")
        return email

    def clean(self):
        cleaned = super().clean()
        email = cleaned.get("email")
        phone = cleaned.get("phone")
        if settings.EMAIL_ONLY_AUTH and not email:
            self.add_error("email", "Email is required in email-only mode.")
        elif not email and not phone:
            self.add_error(None, "Enter an email address or a mobile number.")
        return cleaned


class EmailUserChangeForm(UserChangeForm):
    class Meta:
        model = User
        fields = "__all__"


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    form = EmailUserChangeForm
    add_form = EmailUserCreationForm
    ordering = ("-date_joined",)
    list_display = ("email", "phone", "name", "role", "is_staff", "is_active")
    list_filter = ("role", "is_phone_verified", "is_active", "is_staff")
    search_fields = ("email", "phone", "name", "referral_code")
    readonly_fields = ("date_joined", "last_login", "last_seen", "referral_code")
    fieldsets = (
        (None, {"fields": ("email", "phone", "password")}),
        ("Profile", {"fields": ("name", "avatar", "role", "fcm_token")}),
        ("Wallet & loyalty", {"fields": ("wallet_balance", "loyalty_points", "referral_code", "referred_by")}),
        ("Permissions", {"fields": ("is_active", "is_phone_verified", "is_staff", "is_superuser",
                                    "groups", "user_permissions")}),
        ("Timestamps", {"fields": ("date_joined", "last_login", "last_seen")}),
    )
    add_fieldsets = (
        (None, {"classes": ("wide",),
                "fields": ("email", "phone", "name", "role", "password1", "password2")}),
    )


@admin.register(Address)
class AddressAdmin(admin.ModelAdmin):
    list_display = ("user", "label", "line1", "city", "is_default")
    list_filter = ("label", "city", "is_default")
    search_fields = ("user__email", "user__phone", "line1", "line2", "pincode")


@admin.register(OTP)
class OTPAdmin(admin.ModelAdmin):
    list_display = ("phone", "code", "purpose", "is_used", "expires_at", "created_at")
    list_filter = ("purpose", "is_used")
    search_fields = ("phone", "code")


@admin.register(Favorite)
class FavoriteAdmin(admin.ModelAdmin):
    list_display = ("user", "restaurant", "created_at")
    search_fields = ("user__email", "user__phone", "restaurant__name")
