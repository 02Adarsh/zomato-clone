from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin

from .models import Address, Favorite, OTP, User


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    ordering = ("-date_joined",)
    list_display = ("phone", "name", "role", "wallet_balance", "is_phone_verified", "is_active")
    list_filter = ("role", "is_phone_verified", "is_active", "is_staff")
    search_fields = ("phone", "name", "email", "referral_code")
    readonly_fields = ("date_joined", "last_login", "last_seen", "referral_code")
    fieldsets = (
        (None, {"fields": ("phone", "password")}),
        ("Profile", {"fields": ("name", "email", "avatar", "role", "fcm_token")}),
        ("Wallet & loyalty", {"fields": ("wallet_balance", "loyalty_points", "referral_code", "referred_by")}),
        ("Permissions", {"fields": ("is_active", "is_phone_verified", "is_staff", "is_superuser",
                                    "groups", "user_permissions")}),
        ("Timestamps", {"fields": ("date_joined", "last_login", "last_seen")}),
    )
    add_fieldsets = (
        (None, {"classes": ("wide",),
                "fields": ("phone", "name", "role", "password1", "password2")}),
    )


@admin.register(Address)
class AddressAdmin(admin.ModelAdmin):
    list_display = ("user", "label", "line1", "city", "is_default")
    list_filter = ("label", "city", "is_default")
    search_fields = ("user__phone", "line1", "line2", "pincode")


@admin.register(OTP)
class OTPAdmin(admin.ModelAdmin):
    list_display = ("phone", "code", "purpose", "is_used", "expires_at", "created_at")
    list_filter = ("purpose", "is_used")
    search_fields = ("phone", "code")


@admin.register(Favorite)
class FavoriteAdmin(admin.ModelAdmin):
    list_display = ("user", "restaurant", "created_at")
    search_fields = ("user__phone", "restaurant__name")
