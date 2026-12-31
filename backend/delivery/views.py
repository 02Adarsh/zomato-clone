from datetime import date

from django.db.models import Sum
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from core.permissions import IsDeliveryPartner
from orders.models import Order
from orders.serializers import OrderSerializer

from .models import DeliveryPartner, DeliveryPayout
from .serializers import DeliveryPartnerSerializer, LocationUpdateSerializer, PayoutSerializer
from .services import record_track_point


class DeliveryPartnerViewSet(viewsets.ModelViewSet):
    serializer_class = DeliveryPartnerSerializer
    permission_classes = [IsAuthenticated]
    pagination_class = None

    def get_queryset(self):
        user = self.request.user
        qs = DeliveryPartner.objects.select_related("user")
        if user.is_staff:
            return qs
        return qs.filter(user=user)

    def get_permissions(self):
        if self.request.method in ("POST", "PATCH", "PUT"):
            return [IsDeliveryPartner()]
        return [IsAuthenticated()]

    @action(detail=False, methods=["get", "patch"])
    def me(self, request):
        rider, _ = DeliveryPartner.objects.get_or_create(user=request.user)
        if request.method == "PATCH":
            serializer = self.get_serializer(rider, data=request.data, partial=True)
            serializer.is_valid(raise_exception=True)
            serializer.save()
        return Response(self.get_serializer(rider).data)

    @action(detail=False, methods=["post"], permission_classes=[IsDeliveryPartner])
    def availability(self, request):
        rider, _ = DeliveryPartner.objects.get_or_create(user=request.user)
        rider.is_available = bool(request.data.get("is_available", not rider.is_available))
        rider.save(update_fields=["is_available"])
        return Response({"is_available": rider.is_available})

    @action(detail=False, methods=["post"], permission_classes=[IsDeliveryPartner])
    def location(self, request):
        rider, _ = DeliveryPartner.objects.get_or_create(user=request.user)
        serializer = LocationUpdateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        lat = serializer.validated_data["latitude"]
        lng = serializer.validated_data["longitude"]
        order = rider.orders.filter(status__in=Order.ACTIVE_STATUSES).first()
        if order:
            record_track_point(order, rider, lat, lng)
        else:
            rider.update_location(lat, lng)
        return Response({"message": "Location updated.", "latitude": str(lat), "longitude": str(lng)})

    @action(detail=False, methods=["get"])
    def available_riders(self, request):
        """Riders a restaurant can hand an order to (Zomato-style rider picker)."""
        if request.user.role not in ("restaurant", "admin") and not request.user.is_staff:
            return Response({"detail": "Only restaurant partners can list riders."},
                            status=status.HTTP_403_FORBIDDEN)
        riders = (
            DeliveryPartner.objects.select_related("user")
            .filter(is_active=True)
            .order_by("-is_available", "-rating", "id")
        )
        return Response(
            [
                {
                    "id": rider.id,
                    "name": rider.user.name,
                    "phone": rider.user.phone or "",
                    "vehicle_type": rider.vehicle_type,
                    "vehicle_number": rider.vehicle_number,
                    "rating": str(rider.rating),
                    "is_available": rider.is_available,
                    "total_deliveries": rider.total_deliveries,
                }
                for rider in riders
            ]
        )

    @action(detail=False, methods=["get"], permission_classes=[IsDeliveryPartner])
    def available_orders(self, request):
        """Orders ready for pickup that have no rider yet."""
        orders = (
            Order.objects.filter(rider__isnull=True, status__in=["placed", "accepted", "preparing", "ready"])
            .select_related("restaurant")
            .prefetch_related("items")
            .order_by("-placed_at")[:30]
        )
        return Response(OrderSerializer(orders, many=True, context={"request": request}).data)

    @action(detail=False, methods=["get"], permission_classes=[IsDeliveryPartner])
    def earnings(self, request):
        rider, _ = DeliveryPartner.objects.get_or_create(user=request.user)
        payouts = DeliveryPayout.objects.filter(partner=rider)
        today = rider.orders.filter(delivered_at__date=date.today())
        return Response(
            {
                "total_earnings": str(rider.earnings),
                "total_deliveries": rider.total_deliveries,
                "today_earnings": str(sum(o.delivery_fee + o.tip for o in today)),
                "today_deliveries": today.count(),
                "pending_payout": str(payouts.filter(is_paid=False).aggregate(s=Sum("amount"))["s"] or 0),
                "payouts": PayoutSerializer(payouts[:20], many=True).data,
            }
        )
