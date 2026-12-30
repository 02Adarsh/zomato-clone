from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import PaymentViewSet, razorpay_webhook

router = DefaultRouter()
router.register("payments", PaymentViewSet, basename="payment")

urlpatterns = [
    path("payments/webhook/razorpay/", razorpay_webhook, name="razorpay-webhook"),
    path("", include(router.urls)),
]
