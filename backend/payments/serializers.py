from rest_framework import serializers

from .models import Payment


class PaymentSerializer(serializers.ModelSerializer):
    order_number = serializers.CharField(source="order.order_number", read_only=True)

    class Meta:
        model = Payment
        fields = ("id", "order", "order_number", "gateway", "status", "amount", "currency",
                  "transaction_id", "gateway_order_id", "failure_reason", "created_at")
        read_only_fields = fields


class ConfirmPaymentSerializer(serializers.Serializer):
    success = serializers.BooleanField(default=True)
    razorpay_payment_id = serializers.CharField(required=False, allow_blank=True)
    razorpay_signature = serializers.CharField(required=False, allow_blank=True)
