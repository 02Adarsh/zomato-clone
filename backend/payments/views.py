from django.http import JsonResponse
from django.views.decorators.csrf import csrf_exempt
from rest_framework import status, viewsets
from rest_framework.decorators import action, api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response

from .models import Payment
from .serializers import ConfirmPaymentSerializer, PaymentSerializer
from .services import confirm_payment, create_payment, payment_methods, refund_payment


class PaymentViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = PaymentSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        user = self.request.user
        qs = Payment.objects.select_related("order")
        return qs if user.is_staff else qs.filter(user=user)

    @action(detail=False, methods=["get"])
    def methods(self, request):
        return Response(payment_methods())

    @action(detail=False, methods=["post"])
    def initiate(self, request):
        """Create (or re-use) a payment for an existing order."""
        from orders.models import Order

        order_id = request.data.get("order")
        order = Order.objects.filter(id=order_id, user=request.user).first()
        if not order:
            return Response({"detail": "Order not found."}, status=status.HTTP_404_NOT_FOUND)
        if order.payment_status == Order.PaymentStatus.PAID:
            return Response({"detail": "This order is already paid."},
                            status=status.HTTP_400_BAD_REQUEST)
        existing = order.payments.filter(status=Payment.Status.CREATED).first()
        payment = existing or None
        if not payment:
            payload = create_payment(order)
            return Response(payload, status=status.HTTP_201_CREATED)
        return Response({"gateway": payment.gateway, "payment_id": payment.id,
                         "amount": str(payment.amount), "transaction_id": payment.transaction_id})

    @action(detail=True, methods=["post"])
    def confirm(self, request, pk=None):
        """Mock/UPI confirmation callback. In production Razorpay calls /webhook/."""
        payment = self.get_object()
        serializer = ConfirmPaymentSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        success = serializer.validated_data.get("success", True)
        payment = confirm_payment(payment, success=success,
                                  gateway_response={"status": "success" if success else "failed",
                                                    "method": payment.gateway})
        return Response(PaymentSerializer(payment).data)

    @action(detail=True, methods=["post"])
    def refund(self, request, pk=None):
        if not (request.user.is_staff or request.user.role == "admin"):
            return Response({"detail": "Not allowed."}, status=status.HTTP_403_FORBIDDEN)
        payment = self.get_object()
        refund_payment(payment)
        return Response(PaymentSerializer(payment).data)


@csrf_exempt
@api_view(["POST"])
@permission_classes([AllowAny])
def razorpay_webhook(request):
    """Point the Razorpay dashboard webhook here (payment.captured / failed)."""
    event = request.data.get("event", "")
    entity = (request.data.get("payload", {}).get("payment", {}) or {}).get("entity", {}) or {}
    gateway_order_id = entity.get("order_id")
    payment = Payment.objects.filter(gateway_order_id=gateway_order_id).first()
    if payment and event in {"payment.captured", "payment.failed"}:
        confirm_payment(payment, success=event == "payment.captured", gateway_response=entity)
    return JsonResponse({"status": "ok"})
