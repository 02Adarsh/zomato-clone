from rest_framework import serializers

from restaurants.serializers import AddOnSerializer, ItemVariantSerializer
from restaurants.models import AddOn, ItemVariant, MenuItem

from .models import Cart, CartItem, Order, OrderItem, OrderStatusLog


class CartItemSerializer(serializers.ModelSerializer):
    menu_item_name = serializers.CharField(source="menu_item.name", read_only=True)
    image = serializers.SerializerMethodField()
    is_veg = serializers.BooleanField(source="menu_item.is_veg", read_only=True)
    unit_price = serializers.ReadOnlyField()
    line_total = serializers.ReadOnlyField()
    variant_name = serializers.CharField(source="variant.name", read_only=True, default="")
    addon_details = AddOnSerializer(source="addons", many=True, read_only=True)

    class Meta:
        model = CartItem
        fields = ("id", "menu_item", "menu_item_name", "image", "is_veg", "variant", "variant_name",
                  "addons", "addon_details", "quantity", "notes", "unit_price", "line_total")
        read_only_fields = ("id", "unit_price", "line_total")

    def get_image(self, obj):
        request = self.context.get("request")
        path = obj.menu_item.display_image
        if not path:
            return None
        return request.build_absolute_uri(path) if request and not path.startswith("http") else path


class CartSerializer(serializers.ModelSerializer):
    items = CartItemSerializer(many=True, read_only=True)
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True, default=None)
    restaurant_slug = serializers.CharField(source="restaurant.slug", read_only=True, default=None)
    restaurant_min_order = serializers.DecimalField(
        source="restaurant.min_order", max_digits=8, decimal_places=2, read_only=True, default=None
    )
    restaurant_is_open = serializers.SerializerMethodField()
    coupon_code = serializers.CharField(source="coupon.code", read_only=True, default=None)
    totals = serializers.SerializerMethodField()

    class Meta:
        model = Cart
        fields = ("id", "restaurant", "restaurant_name", "restaurant_slug", "restaurant_min_order",
                  "restaurant_is_open", "coupon_code", "tip", "instructions",
                  "no_cutlery", "contactless", "scheduled_for", "items",
                  "totals", "updated_at")

    def get_restaurant_is_open(self, obj):
        return obj.restaurant.is_currently_open if obj.restaurant else False

    def get_totals(self, obj):
        from .services import calculate_totals

        totals = calculate_totals(obj, coupon=obj.coupon, tip=obj.tip)
        return {k: (str(v) if hasattr(v, "as_tuple") else v) for k, v in totals.items()}


class AddToCartSerializer(serializers.Serializer):
    menu_item = serializers.PrimaryKeyRelatedField(queryset=MenuItem.objects.filter(is_available=True))
    quantity = serializers.IntegerField(min_value=1, max_value=30, default=1)
    variant = serializers.PrimaryKeyRelatedField(
        queryset=ItemVariant.objects.all(), required=False, allow_null=True
    )
    addons = serializers.PrimaryKeyRelatedField(
        queryset=AddOn.objects.all(), many=True, required=False
    )
    notes = serializers.CharField(max_length=200, required=False, allow_blank=True)


class UpdateCartItemSerializer(serializers.Serializer):
    quantity = serializers.IntegerField(min_value=0, max_value=30)


class OrderItemSerializer(serializers.ModelSerializer):
    class Meta:
        model = OrderItem
        fields = ("id", "name", "variant_name", "addons", "unit_price", "quantity", "total",
                  "is_veg", "image", "menu_item")


class OrderStatusLogSerializer(serializers.ModelSerializer):
    label = serializers.CharField(source="get_status_display", read_only=True)

    class Meta:
        model = OrderStatusLog
        fields = ("id", "status", "label", "note", "created_at")


class RiderSerializer(serializers.Serializer):
    id = serializers.IntegerField()
    name = serializers.CharField()
    phone = serializers.CharField()
    vehicle_type = serializers.CharField()
    vehicle_number = serializers.CharField()
    rating = serializers.DecimalField(max_digits=3, decimal_places=1)
    current_latitude = serializers.DecimalField(max_digits=9, decimal_places=6, allow_null=True)
    current_longitude = serializers.DecimalField(max_digits=9, decimal_places=6, allow_null=True)


class OrderSerializer(serializers.ModelSerializer):
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True)
    restaurant_slug = serializers.CharField(source="restaurant.slug", read_only=True)
    restaurant_image = serializers.SerializerMethodField()
    items = OrderItemSerializer(many=True, read_only=True)
    items_count = serializers.ReadOnlyField()
    status_label = serializers.CharField(source="get_status_display", read_only=True)
    can_cancel = serializers.ReadOnlyField()
    is_active = serializers.ReadOnlyField()
    rider = serializers.SerializerMethodField()

    class Meta:
        model = Order
        fields = ("id", "order_number", "restaurant", "restaurant_name", "restaurant_slug",
                  "restaurant_image", "status", "status_label", "payment_method", "payment_status",
                  "subtotal", "delivery_fee", "packaging_charge", "tax_amount", "platform_fee",
                  "discount", "wallet_used", "tip", "total", "coupon", "items", "items_count",
                  "delivery_address", "delivery_name", "delivery_phone", "instructions",
                  "eta_minutes", "placed_at", "delivered_at", "can_cancel", "is_active", "rider",
                  "scheduled_for", "delivery_otp")
        read_only_fields = fields

    def get_restaurant_image(self, obj):
        request = self.context.get("request")
        path = obj.restaurant.image
        if not path:
            return None
        return request.build_absolute_uri(path) if request and not path.startswith("http") else path

    def get_rider(self, obj):
        if not obj.rider:
            return None
        r = obj.rider
        return RiderSerializer(
            {
                "id": r.id,
                "name": r.user.name,
                "phone": r.user.phone or "",
                "vehicle_type": r.vehicle_type,
                "vehicle_number": r.vehicle_number,
                "rating": r.rating,
                "current_latitude": r.current_latitude,
                "current_longitude": r.current_longitude,
            }
        ).data


class OrderDetailSerializer(OrderSerializer):
    status_logs = OrderStatusLogSerializer(many=True, read_only=True)
    restaurant_phone = serializers.SerializerMethodField()

    def get_restaurant_phone(self, obj):
        return obj.restaurant.owner.phone or ""

    class Meta(OrderSerializer.Meta):
        fields = OrderSerializer.Meta.fields + ("status_logs", "restaurant_phone",
                                                "cancelled_reason", "accepted_at",
                                                "picked_up_at", "cancelled_at")


class PlaceOrderSerializer(serializers.Serializer):
    address = serializers.IntegerField()
    payment_method = serializers.ChoiceField(
        choices=["cod", "upi", "card", "netbanking", "wallet"], default="cod"
    )
    coupon_code = serializers.CharField(required=False, allow_blank=True, allow_null=True)
    wallet_used = serializers.DecimalField(max_digits=8, decimal_places=2, default=0, min_value=0)
    tip = serializers.DecimalField(max_digits=7, decimal_places=2, default=0, min_value=0)
    instructions = serializers.CharField(max_length=255, required=False, allow_blank=True)
    scheduled_for = serializers.DateTimeField(required=False, allow_null=True)

    def validate_address(self, value):
        from accounts.models import Address

        user = self.context["request"].user
        if not Address.objects.filter(id=value, user=user).exists():
            raise serializers.ValidationError("Address not found in your saved addresses.")
        return value


class CancelOrderSerializer(serializers.Serializer):
    reason = serializers.CharField(max_length=255, required=False, allow_blank=True)
