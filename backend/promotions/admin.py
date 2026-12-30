from django.contrib import admin
from django.utils.html import format_html

from .models import Coupon, CouponRedemption, Offer


@admin.register(Coupon)
class CouponAdmin(admin.ModelAdmin):
    list_display = ("code", "title", "discount_type", "value", "min_order", "restaurant",
                    "is_active", "valid_to")
    list_filter = ("discount_type", "is_active", "is_promoted", "first_order_only")
    search_fields = ("code", "title")
    list_editable = ("is_active",)


@admin.register(CouponRedemption)
class CouponRedemptionAdmin(admin.ModelAdmin):
    list_display = ("coupon", "user", "order", "discount_amount", "created_at")
    search_fields = ("coupon__code", "user__phone")


@admin.register(Offer)
class OfferAdmin(admin.ModelAdmin):
    list_display = ("preview", "title", "placement", "coupon", "position", "is_active")
    list_filter = ("placement", "is_active")
    list_editable = ("position", "is_active")
    search_fields = ("title", "subtitle")
    actions = ("activate", "deactivate")

    @admin.display(description="Banner")
    def preview(self, obj):
        url = getattr(obj, "image_url", "") or ""
        if not url and getattr(obj, "image", None):
            url = obj.image.url
        if not url:
            return "—"
        return format_html(
            '<img src="{}" style="height:38px;border-radius:6px;object-fit:cover" />', url
        )

    @admin.action(description="Activate banners")
    def activate(self, request, queryset):
        queryset.update(is_active=True)

    @admin.action(description="Deactivate banners")
    def deactivate(self, request, queryset):
        queryset.update(is_active=False)
