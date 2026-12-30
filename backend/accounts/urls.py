from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import (
    AddressViewSet,
    FavoriteViewSet,
    MeView,
    WalletView,
    check_phone,
    update_fcm_token,
)

router = DefaultRouter()
router.register("addresses", AddressViewSet, basename="address")
router.register("favorites", FavoriteViewSet, basename="favorite")

urlpatterns = [
    path("me/", MeView.as_view(), name="me"),
    path("me/fcm-token/", update_fcm_token, name="fcm-token"),
    path("wallet/", WalletView.as_view(), name="wallet"),
    path("auth/check-phone/", check_phone, name="check-phone"),
    path("", include(router.urls)),
]
