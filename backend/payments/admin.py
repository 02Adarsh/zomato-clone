from django.contrib import admin

from .models import Payment


@admin.register(Payment)
class PaymentAdmin(admin.ModelAdmin):
    list_display = ("transaction_id", "order", "gateway", "status", "amount", "created_at")
    list_filter = ("gateway", "status")
    search_fields = ("transaction_id", "order__order_number", "user__phone")
    readonly_fields = ("transaction_id", "gateway_response")
