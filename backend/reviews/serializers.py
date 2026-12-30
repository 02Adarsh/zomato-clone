from rest_framework import serializers

from restaurants.models import Restaurant

from .models import Review


class ReviewSerializer(serializers.ModelSerializer):
    user_name = serializers.SerializerMethodField()
    user_avatar = serializers.SerializerMethodField()
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True)
    created_label = serializers.SerializerMethodField()

    class Meta:
        model = Review
        fields = ("id", "user", "user_name", "user_avatar", "restaurant", "restaurant_name",
                  "order", "rating", "delivery_rating", "comment", "images",
                  "is_verified_order", "helpful_count", "owner_response",
                  "owner_responded_at", "created_at", "created_label")
        read_only_fields = ("id", "user", "is_verified_order", "helpful_count",
                            "owner_response", "owner_responded_at", "created_at")

    def get_user_name(self, obj):
        parts = (obj.user.name or "Zomato user").split(" ")
        return f"{parts[0]} {parts[-1][0]}." if len(parts) > 1 else parts[0]

    def get_user_avatar(self, obj):
        request = self.context.get("request")
        if not obj.user.avatar:
            return None
        return request.build_absolute_uri(obj.user.avatar.url) if request else obj.user.avatar.url

    def get_created_label(self, obj):
        from django.utils import timezone

        delta = timezone.now() - obj.created_at
        if delta.days > 30:
            return obj.created_at.strftime("%d %b %Y")
        if delta.days >= 1:
            return f"{delta.days} day{'s' if delta.days > 1 else ''} ago"
        if delta.seconds >= 3600:
            return f"{delta.seconds // 3600} hours ago"
        return "Just now"


class CreateReviewSerializer(serializers.ModelSerializer):
    # The restaurant is derived from the order, so it may be omitted by the app.
    restaurant = serializers.PrimaryKeyRelatedField(
        queryset=Restaurant.objects.all(), required=False
    )

    class Meta:
        model = Review
        fields = ("restaurant", "order", "rating", "delivery_rating", "comment", "images")

    def validate(self, attrs):
        user = self.context["request"].user
        order = attrs.get("order")
        if order:
            if order.user != user:
                raise serializers.ValidationError("You can only review your own orders.")
            if order.status != "delivered":
                raise serializers.ValidationError("You can review only after the order is delivered.")
            if Review.objects.filter(user=user, order=order).exists():
                raise serializers.ValidationError("You have already reviewed this order.")
            attrs["restaurant"] = order.restaurant
        if Review.objects.filter(user=user, restaurant=attrs.get("restaurant"),
                                 order__isnull=True).exists() and not order:
            raise serializers.ValidationError("You have already reviewed this restaurant.")
        return attrs

    def create(self, validated_data):
        validated_data["user"] = self.context["request"].user
        return super().create(validated_data)


class OwnerResponseSerializer(serializers.Serializer):
    response = serializers.CharField(max_length=1000)
