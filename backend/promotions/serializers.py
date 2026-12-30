from rest_framework import serializers

from .models import Coupon, Offer


class CouponSerializer(serializers.ModelSerializer):
    headline = serializers.ReadOnlyField()
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True, default=None)

    class Meta:
        model = Coupon
        fields = ("id", "code", "title", "description", "discount_type", "value", "max_discount",
                  "min_order", "restaurant", "restaurant_name", "first_order_only", "headline",
                  "banner_color", "valid_from", "valid_to", "per_user_limit", "is_active")
        read_only_fields = ("id",)


class OfferSerializer(serializers.ModelSerializer):
    coupon_code = serializers.CharField(source="coupon.code", read_only=True, default=None)
    image = serializers.SerializerMethodField()

    class Meta:
        model = Offer
        fields = ("id", "title", "subtitle", "image", "image_url", "background_color",
                  "text_color", "placement", "coupon", "coupon_code", "cta_label",
                  "deep_link", "position", "starts_at", "ends_at")

    def get_image(self, obj):
        request = self.context.get("request")
        path = obj.image.url if obj.image else (obj.image_url or "")
        if not path:
            return None
        if path.startswith("http") or not request:
            return path
        return request.build_absolute_uri(path)


class CouponValidateSerializer(serializers.Serializer):
    code = serializers.CharField(max_length=24)
    restaurant = serializers.IntegerField(required=False, allow_null=True)
    subtotal = serializers.DecimalField(max_digits=10, decimal_places=2, required=False, default=0)
