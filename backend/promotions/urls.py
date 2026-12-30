from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import CouponViewSet, OfferViewSet, validate_coupon

router = DefaultRouter()
router.register("coupons", CouponViewSet, basename="coupon")
router.register("offers", OfferViewSet, basename="offer")

urlpatterns = [
    path("coupons/validate/", validate_coupon, name="coupon-validate"),
    path("", include(router.urls)),
]
