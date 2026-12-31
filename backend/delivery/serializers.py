from rest_framework import serializers

from .models import DeliveryPartner, DeliveryPayout, OrderTrackPoint


class DeliveryPartnerSerializer(serializers.ModelSerializer):
    name = serializers.CharField(source="user.name", read_only=True)
    phone = serializers.SerializerMethodField()
    active_order = serializers.SerializerMethodField()

    class Meta:
        model = DeliveryPartner
        fields = ("id", "name", "phone", "vehicle_type", "vehicle_number", "city",
                  "current_latitude", "current_longitude", "is_available", "is_active",
                  "is_verified", "rating", "total_deliveries", "earnings", "active_order")
        read_only_fields = ("id", "rating", "total_deliveries", "earnings", "is_verified")

    def get_phone(self, obj):
        return obj.user.phone or ""

    def get_active_order(self, obj):
        order = obj.orders.filter(status__in=["accepted", "preparing", "ready", "picked_up",
                                              "out_for_delivery"]).first()
        if not order:
            return None
        return {
            "id": order.id,
            "order_number": order.order_number,
            "restaurant": order.restaurant.name,
            "status": order.status,
            "total": str(order.total),
            "earn": str(order.delivery_fee + order.tip),
        }


class LocationUpdateSerializer(serializers.Serializer):
    latitude = serializers.DecimalField(max_digits=9, decimal_places=6)
    longitude = serializers.DecimalField(max_digits=9, decimal_places=6)


class TrackPointSerializer(serializers.ModelSerializer):
    class Meta:
        model = OrderTrackPoint
        fields = ("latitude", "longitude", "recorded_at")


class PayoutSerializer(serializers.ModelSerializer):
    order_number = serializers.CharField(source="order.order_number", read_only=True)

    class Meta:
        model = DeliveryPayout
        fields = ("id", "order", "order_number", "amount", "is_paid", "created_at")
