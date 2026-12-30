from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import (
    CartCouponView,
    CartItemDetailView,
    CartItemsView,
    CartPreferencesView,
    CartView,
    OrderViewSet,
)

router = DefaultRouter()
router.register("orders", OrderViewSet, basename="order")

urlpatterns = [
    path("cart/", CartView.as_view(), name="cart"),
    path("cart/items/", CartItemsView.as_view(), name="cart-items"),
    path("cart/items/<int:pk>/", CartItemDetailView.as_view(), name="cart-item-detail"),
    path("cart/coupon/", CartCouponView.as_view(), name="cart-coupon"),
    path("cart/preferences/", CartPreferencesView.as_view(), name="cart-preferences"),
    path("", include(router.urls)),
]
