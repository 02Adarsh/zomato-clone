from django.contrib import admin

from .models import DeliveryPartner, DeliveryPayout, OrderTrackPoint


@admin.register(DeliveryPartner)
class DeliveryPartnerAdmin(admin.ModelAdmin):
    list_display = ("user", "vehicle_type", "vehicle_number", "city", "is_available",
                    "is_verified", "rating", "total_deliveries")
    list_filter = ("city", "vehicle_type", "is_available", "is_verified")
    search_fields = ("user__name", "user__phone", "vehicle_number")
    list_editable = ("is_available", "is_verified")


@admin.register(OrderTrackPoint)
class OrderTrackPointAdmin(admin.ModelAdmin):
    list_display = ("order", "rider", "latitude", "longitude", "recorded_at")


@admin.register(DeliveryPayout)
class DeliveryPayoutAdmin(admin.ModelAdmin):
    list_display = ("partner", "order", "amount", "is_paid", "created_at")
    list_filter = ("is_paid",)
