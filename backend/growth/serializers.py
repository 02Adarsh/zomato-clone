from rest_framework import serializers

from restaurants.serializers import MenuItemSerializer, RestaurantListSerializer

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


def _abs_image(obj, request, field="image"):
    image = getattr(obj, field, None)
    if not image:
        return None
    try:
        url = image.url
    except ValueError:
        return None
    return request.build_absolute_uri(url) if request else url


class MembershipPlanSerializer(serializers.ModelSerializer):
    class Meta:
        model = MembershipPlan
        fields = (
            "id", "code", "name", "tier", "tagline", "price", "duration_days",
            "free_delivery_above", "partner_discount_percent", "partner_discount_cap",
            "priority_delivery", "surge_waived", "no_delay_guarantee", "benefits",
            "badge_color",
        )


class MembershipSerializer(serializers.ModelSerializer):
    plan = MembershipPlanSerializer(read_only=True)
    is_live = serializers.BooleanField(read_only=True)
    days_left = serializers.IntegerField(read_only=True)

    class Meta:
        model = Membership
        fields = (
            "id", "plan", "status", "started_at", "expires_at", "auto_renew",
            "amount_paid", "orders_saved", "total_saved", "is_live", "days_left",
        )


class MealPlanSerializer(serializers.ModelSerializer):
    image = serializers.SerializerMethodField()
    total_price = serializers.SerializerMethodField()

    class Meta:
        model = MealPlan
        fields = (
            "id", "code", "name", "description", "days", "meals_per_day",
            "price_per_meal", "calories_per_day", "tags", "image", "image_credit",
            "total_price",
        )

    def get_image(self, obj):
        return _abs_image(obj, self.context.get("request"))

    def get_total_price(self, obj):
        return str(obj.price_per_meal * obj.meals_per_day * obj.days)


class MealPlanSubscriptionSerializer(serializers.ModelSerializer):
    plan = MealPlanSerializer(read_only=True)

    class Meta:
        model = MealPlanSubscription
        fields = ("id", "plan", "status", "started_on", "ends_on", "meals_remaining",
                  "preference", "amount_paid")


class DishCollectionSerializer(serializers.ModelSerializer):
    image = serializers.SerializerMethodField()
    items = serializers.SerializerMethodField()
    item_count = serializers.SerializerMethodField()

    class Meta:
        model = DishCollection
        fields = ("id", "slug", "title", "subtitle", "kind", "image", "image_credit",
                  "position", "items", "item_count")

    def get_image(self, obj):
        return _abs_image(obj, self.context.get("request"))

    def get_items(self, obj):
        items = [i for i in obj.items.all() if i.is_available][:10]
        return MenuItemSerializer(items, many=True, context=self.context).data

    def get_item_count(self, obj):
        return obj.items.count()


class TableBookingSerializer(serializers.ModelSerializer):
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True)
    restaurant_slug = serializers.CharField(source="restaurant.slug", read_only=True)
    restaurant_image = serializers.SerializerMethodField()
    status_label = serializers.CharField(source="get_status_display", read_only=True)

    class Meta:
        model = TableBooking
        fields = (
            "id", "restaurant", "restaurant_name", "restaurant_slug", "restaurant_image",
            "booking_date", "slot", "guests", "occasion", "notes", "status",
            "status_label", "confirmation_code", "covers_charge", "created_at",
        )
        read_only_fields = ("status", "confirmation_code", "covers_charge")

    def get_restaurant_image(self, obj):
        return _abs_image(obj.restaurant, self.context.get("request"), "cover_image")


class GiftCardSerializer(serializers.ModelSerializer):
    status_label = serializers.CharField(source="get_status_display", read_only=True)
    is_usable = serializers.BooleanField(read_only=True)

    class Meta:
        model = GiftCard
        fields = ("id", "code", "recipient_name", "recipient_phone", "message", "amount",
                  "balance", "status", "status_label", "is_usable", "expires_on",
                  "created_at")
        read_only_fields = ("code", "balance", "status")


class SupportMessageSerializer(serializers.ModelSerializer):
    class Meta:
        model = SupportMessage
        fields = ("id", "body", "is_agent", "author_name", "created_at")


class SupportTicketSerializer(serializers.ModelSerializer):
    messages = SupportMessageSerializer(many=True, read_only=True)
    status_label = serializers.CharField(source="get_status_display", read_only=True)
    category_label = serializers.CharField(source="get_category_display", read_only=True)
    order_number = serializers.CharField(source="order.order_number", read_only=True)

    class Meta:
        model = SupportTicket
        fields = ("id", "order", "order_number", "subject", "category", "category_label",
                  "status", "status_label", "resolution", "messages", "created_at")
        read_only_fields = ("status", "resolution")
