from django.db.models import Q
from django.utils import timezone
from rest_framework import status, viewsets
from rest_framework.decorators import action, api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from restaurants.models import Restaurant

from .models import Coupon, Offer
from .serializers import CouponSerializer, CouponValidateSerializer, OfferSerializer


class CouponViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = CouponSerializer
    permission_classes = [AllowAny]
    pagination_class = None
    lookup_field = "code"

    def get_queryset(self):
        return Coupon.objects.active().filter(is_promoted=True).select_related("restaurant")

    @action(detail=False, methods=["get"])
    def available(self, request):
        """Coupons usable for a given restaurant (or platform-wide)."""
        restaurant_id = request.query_params.get("restaurant")
        qs = self.get_queryset()
        if restaurant_id:
            qs = qs.filter(Q(restaurant_id=restaurant_id) | Q(restaurant__isnull=True))
        return Response(self.get_serializer(qs, many=True).data)


class OfferViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = OfferSerializer
    permission_classes = [AllowAny]
    pagination_class = None

    def get_queryset(self):
        now = timezone.now()
        qs = Offer.objects.filter(is_active=True, starts_at__lte=now).filter(
            Q(ends_at__isnull=True) | Q(ends_at__gte=now)
        )
        placement = self.request.query_params.get("placement")
        if placement:
            qs = qs.filter(placement=placement)
        return qs.order_by("position")


@api_view(["POST"])
@permission_classes([AllowAny])
def validate_coupon(request):
    """Pre-checkout coupon validation — returns the rupee discount for a cart."""
    serializer = CouponValidateSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    code = serializer.validated_data["code"].upper().strip()
    subtotal = serializer.validated_data.get("subtotal", 0)
    restaurant_id = serializer.validated_data.get("restaurant")

    coupon = Coupon.objects.filter(code=code).first()
    if not coupon:
        return Response({"valid": False, "detail": "Invalid coupon code."},
                        status=status.HTTP_404_NOT_FOUND)

    restaurant = Restaurant.objects.filter(id=restaurant_id).first() if restaurant_id else None
    discount, delivery_discount, error = coupon.validate_for(
        request.user, subtotal, restaurant, delivery_fee=29
    )
    if error:
        return Response({"valid": False, "detail": error, "coupon": CouponSerializer(coupon).data},
                        status=status.HTTP_400_BAD_REQUEST)

    return Response(
        {
            "valid": True,
            "coupon": CouponSerializer(coupon).data,
            "discount": discount,
            "delivery_discount": delivery_discount,
            "message": f"Coupon applied — you saved ₹{discount or delivery_discount:.0f}",
        }
    )
