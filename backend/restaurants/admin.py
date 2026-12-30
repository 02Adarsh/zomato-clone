from django.contrib import admin

from .models import AddOn, Cuisine, ItemVariant, MenuCategory, MenuItem, Restaurant, RestaurantImage


class ItemVariantInline(admin.TabularInline):
    model = ItemVariant
    extra = 1


class AddOnInline(admin.TabularInline):
    model = AddOn
    extra = 1


@admin.register(Cuisine)
class CuisineAdmin(admin.ModelAdmin):
    list_display = ("name", "slug", "is_popular")
    list_editable = ("is_popular",)
    prepopulated_fields = {"slug": ("name",)}


@admin.register(Restaurant)
class RestaurantAdmin(admin.ModelAdmin):
    actions = ("make_open", "make_closed", "feature_home", "unfeature_home", "approve_restaurant")

    @admin.action(description="Mark selected restaurants OPEN")
    def make_open(self, request, queryset):
        queryset.update(is_open=True)

    @admin.action(description="Mark selected restaurants CLOSED")
    def make_closed(self, request, queryset):
        queryset.update(is_open=False)

    @admin.action(description="Show on home (feature)")
    def feature_home(self, request, queryset):
        queryset.update(is_promoted=True)

    @admin.action(description="Remove from home")
    def unfeature_home(self, request, queryset):
        queryset.update(is_promoted=False)

    @admin.action(description="Approve & activate")
    def approve_restaurant(self, request, queryset):
        queryset.update(is_active=True, is_verified=True)

    list_display = ("name", "locality", "city", "rating", "is_open", "is_active", "is_promoted")
    list_filter = ("city", "veg_type", "is_open", "is_active", "is_promoted", "cuisines")
    search_fields = ("name", "locality", "city", "owner__phone")
    prepopulated_fields = {"slug": ("name", "locality")}
    filter_horizontal = ("cuisines",)
    list_editable = ("is_open", "is_active", "is_promoted")
    fieldsets = (
        ("Identity", {"fields": ("owner", "name", "slug", "description", "cuisines", "veg_type")}),
        ("Location", {"fields": ("line1", "locality", "city", "state", "pincode", "latitude", "longitude")}),
        ("Presentation", {"fields": ("cover_image", "cover_image_url", "logo", "is_promoted")}),
        ("Commercial", {"fields": ("price_for_two", "delivery_fee", "min_order", "packaging_charge",
                                   "commission_percent", "accepts_online_payment")}),
        ("Operations", {"fields": ("opening_time", "closing_time", "is_open", "is_active",
                                   "is_verified", "delivery_radius_km", "avg_prep_minutes")}),
        ("Stats", {"fields": ("rating", "rating_count", "order_count")}),
    )


@admin.register(MenuCategory)
class MenuCategoryAdmin(admin.ModelAdmin):
    list_display = ("name", "restaurant", "position", "is_active")
    list_filter = ("restaurant",)


@admin.register(MenuItem)
class MenuItemAdmin(admin.ModelAdmin):
    list_display = ("name", "restaurant", "category", "price", "is_veg", "is_available", "is_bestseller")
    list_filter = ("restaurant", "is_veg", "is_available", "is_bestseller")
    search_fields = ("name", "restaurant__name")
    list_editable = ("price", "is_available", "is_bestseller")
    inlines = [ItemVariantInline, AddOnInline]


@admin.register(RestaurantImage)
class RestaurantImageAdmin(admin.ModelAdmin):
    list_display = ("restaurant", "caption", "position")
