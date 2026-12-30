from django.contrib import admin
from django.utils.html import format_html

from .models import Cart, CartItem, Order, OrderItem, OrderStatusLog


class OrderItemInline(admin.TabularInline):
    model = OrderItem
    extra = 0
    readonly_fields = ("name", "variant_name", "unit_price", "quantity", "total")


class OrderStatusLogInline(admin.TabularInline):
    model = OrderStatusLog
    extra = 0
    readonly_fields = ("status", "note", "actor", "created_at")


@admin.register(Order)
class OrderAdmin(admin.ModelAdmin):
    list_display = ("order_number", "user", "restaurant", "status", "payment_method",
                    "payment_status", "total", "placed_at")
    list_filter = ("status", "payment_method", "payment_status", "restaurant")
    search_fields = ("order_number", "user__phone", "user__name", "restaurant__name")
    date_hierarchy = "placed_at"
    readonly_fields = ("order_number", "placed_at", "subtotal", "total", "delivery_otp")
    inlines = [OrderItemInline, OrderStatusLogInline]
    actions = ["mark_out_for_delivery", "mark_delivered"]

    @admin.action(description="Mark selected orders as out for delivery")
    def mark_out_for_delivery(self, request, queryset):
        for order in queryset:
            order.set_status(Order.Status.OUT_FOR_DELIVERY, note="Updated from admin")
        self.message_user(request, f"{queryset.count()} order(s) updated.")

    @admin.action(description="Mark selected orders as delivered")
    def mark_delivered(self, request, queryset):
        for order in queryset:
            order.set_status(Order.Status.DELIVERED, note="Updated from admin")
        self.message_user(request, f"{queryset.count()} order(s) delivered.")


@admin.register(Cart)
class CartAdmin(admin.ModelAdmin):
    list_display = ("user", "restaurant", "item_count", "subtotal", "updated_at")
    search_fields = ("user__phone",)


@admin.register(OrderStatusLog)
class OrderStatusLogAdmin(admin.ModelAdmin):
    list_display = ("order", "status", "note", "created_at")
    list_filter = ("status",)
