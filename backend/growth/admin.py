from django.contrib import admin

from .models import (
    DishCollection,
    GiftCard,
    MealPlan,
    MealPlanSubscription,
    Membership,
    MembershipPlan,
    SupportMessage,
    SupportTicket,
    TableBooking,
)


class SupportMessageInline(admin.TabularInline):
    model = SupportMessage
    extra = 0


@admin.register(MembershipPlan)
class MembershipPlanAdmin(admin.ModelAdmin):
    list_display = ("name", "tier", "price", "duration_days", "free_delivery_above", "is_active")
    list_filter = ("tier", "is_active")
    prepopulated_fields = {"code": ("name",)}


@admin.register(Membership)
class MembershipAdmin(admin.ModelAdmin):
    list_display = ("user", "plan", "status", "started_at", "expires_at", "auto_renew")
    list_filter = ("status", "plan")
    search_fields = ("user__phone", "user__name")


@admin.register(MealPlan)
class MealPlanAdmin(admin.ModelAdmin):
    list_display = ("name", "days", "meals_per_day", "price_per_meal", "calories_per_day", "is_active")
    prepopulated_fields = {"code": ("name",)}


@admin.register(MealPlanSubscription)
class MealPlanSubscriptionAdmin(admin.ModelAdmin):
    list_display = ("user", "plan", "status", "started_on", "ends_on", "meals_remaining")
    list_filter = ("status", "plan")


@admin.register(DishCollection)
class DishCollectionAdmin(admin.ModelAdmin):
    list_display = ("title", "kind", "position", "is_active")
    list_filter = ("kind", "is_active")
    filter_horizontal = ("items",)
    prepopulated_fields = {"slug": ("title",)}


@admin.register(TableBooking)
class TableBookingAdmin(admin.ModelAdmin):
    list_display = ("restaurant", "user", "booking_date", "slot", "guests", "status")
    list_filter = ("status", "booking_date")
    search_fields = ("user__phone", "restaurant__name", "confirmation_code")


@admin.register(GiftCard)
class GiftCardAdmin(admin.ModelAdmin):
    list_display = ("code", "amount", "balance", "status", "recipient_name", "expires_on")
    list_filter = ("status",)
    search_fields = ("code", "recipient_phone")


@admin.register(SupportTicket)
class SupportTicketAdmin(admin.ModelAdmin):
    list_display = ("id", "user", "subject", "category", "status", "created_at")
    list_filter = ("status", "category")
    inlines = [SupportMessageInline]
