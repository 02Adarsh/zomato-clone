from django.conf import settings
from django.contrib.auth import get_user_model
from django.db.models import Q
from django.utils import timezone
from rest_framework import status, viewsets
from rest_framework.decorators import action, api_view, permission_classes, throttle_classes
from django.http import Http404
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from core.permissions import IsOwnerOrReadOnly

from .models import Address, EmailOTP, Favorite, OTP
from .serializers import (
    AddressSerializer,
    EmailOTPRequestSerializer,
    EmailOTPVerifySerializer,
    EmailPasswordLoginSerializer,
    EmailPasswordResetConfirmSerializer,
    EmailPasswordResetSerializer,
    FavoriteSerializer,
    GoogleLoginSerializer,
    LoginSerializer,
    OTPRequestSerializer,
    OTPVerifySerializer,
    RegisterSerializer,
    UserSerializer,
    tokens_for,
)
from .services import (
    normalise_phone,
    send_otp_email,
    send_otp_sms,
    touch_last_seen,
    verify_google_id_token,
)

User = get_user_model()


class EmailOnlyAuthMixin:
    """Disable legacy login methods when the deployment is email-only."""

    def dispatch(self, request, *args, **kwargs):
        if settings.EMAIL_ONLY_AUTH:
            raise Http404()
        return super().dispatch(request, *args, **kwargs)


class RegisterView(EmailOnlyAuthMixin, APIView):
    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        payload = {"user": UserSerializer(user, context={"request": request}).data}
        if user.has_usable_password():
            payload["tokens"] = tokens_for(user)
            payload["message"] = "Account created. You can start ordering."
        else:
            otp = OTP.issue(user.phone, OTP.Purpose.SIGNUP, settings.OTP_TTL_SECONDS)
            send_otp_sms(user.phone, otp.code, "signup")
            payload["message"] = "Account created. Enter the OTP sent to your mobile."
            payload["otp_required"] = True
            if settings.OTP_DEBUG_RETURN:
                payload["debug_otp"] = otp.code
        return Response(payload, status=status.HTTP_201_CREATED)


class LoginView(EmailOnlyAuthMixin, APIView):
    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone"]
        password = serializer.validated_data["password"]
        user = User.objects.filter(phone=phone).first()
        if not user or not user.check_password(password):
            return Response(
                {"detail": "Invalid mobile number or password.", "errors": {}, "code": 401},
                status=status.HTTP_401_UNAUTHORIZED,
            )
        if not user.is_active:
            return Response({"detail": "This account is disabled."}, status=status.HTTP_403_FORBIDDEN)
        touch_last_seen(user)
        return Response({"user": UserSerializer(user, context={"request": request}).data,
                         "tokens": tokens_for(user)})


class EmailPasswordLoginView(APIView):
    """Email + password login, available alongside email OTP in every mode."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = EmailPasswordLoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        email = serializer.validated_data["email"]
        password = serializer.validated_data["password"]
        user = User.objects.filter(email__iexact=email).first()
        # Do not reveal whether an email or password is wrong.
        if (
            not user
            or not user.is_active
            or not user.has_usable_password()
            or not user.check_password(password)
        ):
            return Response(
                {"detail": "Invalid email or password.", "code": "invalid_credentials"},
                status=status.HTTP_401_UNAUTHORIZED,
            )
        touch_last_seen(user)
        return Response(_login_payload(request, user))


class OTPRequestView(EmailOnlyAuthMixin, APIView):
    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = OTPRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone"]
        otp = OTP.issue(phone, OTP.Purpose.LOGIN, settings.OTP_TTL_SECONDS)
        send_otp_sms(phone, otp.code, "login")
        data = {
            "message": f"OTP sent to +91 {phone}",
            "expires_in": settings.OTP_TTL_SECONDS,
            "is_new_user": not User.objects.filter(phone=phone).exists(),
        }
        if settings.OTP_DEBUG_RETURN:
            data["debug_otp"] = otp.code
        return Response(data)


class OTPVerifyView(EmailOnlyAuthMixin, APIView):
    """Verify an OTP and log in (creating the account on first successful login)."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = OTPVerifySerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone"]
        code = serializer.validated_data["code"]

        otp = (
            OTP.objects.filter(phone=phone, is_used=False)
            .order_by("-created_at")
            .first()
        )
        if not otp:
            return Response({"detail": "No OTP requested for this number."},
                            status=status.HTTP_400_BAD_REQUEST)
        if otp.attempts >= 5:
            return Response({"detail": "Too many wrong attempts. Request a new OTP."},
                            status=status.HTTP_429_TOO_MANY_REQUESTS)
        if otp.expires_at <= timezone.now():
            return Response({"detail": "OTP expired. Please request a new one."},
                            status=status.HTTP_400_BAD_REQUEST)
        if otp.code != code:
            otp.attempts += 1
            otp.save(update_fields=["attempts"])
            return Response({"detail": "Incorrect OTP. Please try again."},
                            status=status.HTTP_400_BAD_REQUEST)

        otp.is_used = True
        otp.save(update_fields=["is_used"])

        user, created = User.objects.get_or_create(
            phone=phone,
            defaults={"name": serializer.validated_data.get("name") or "", "is_phone_verified": True},
        )
        if not user.is_phone_verified:
            user.is_phone_verified = True
        if serializer.validated_data.get("name") and not user.name:
            user.name = serializer.validated_data["name"]
        touch_last_seen(user)

        return Response(
            {
                "user": UserSerializer(user, context={"request": request}).data,
                "tokens": tokens_for(user),
                "is_new_user": created,
            },
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )


class LogoutView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        token = request.data.get("refresh")
        if token:
            try:
                RefreshToken(token).blacklist()
            except (TokenError, AttributeError):
                pass
        return Response({"message": "Logged out."})


class MeView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser, JSONParser]

    def get(self, request):
        return Response(UserSerializer(request.user, context={"request": request}).data)

    def patch(self, request):
        serializer = UserSerializer(
            request.user, data=request.data, partial=True, context={"request": request}
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def delete(self, request):
        user = request.user
        user.is_active = False
        user.fcm_token = ""
        user.save(update_fields=["is_active", "fcm_token"])
        return Response({"message": "Account deactivated. Contact support to restore it."},
                        status=status.HTTP_200_OK)


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def update_fcm_token(request):
    token = (request.data.get("fcm_token") or "").strip()
    request.user.fcm_token = token
    request.user.save(update_fields=["fcm_token"])
    return Response({"message": "Device registered for push notifications."})


class AddressViewSet(viewsets.ModelViewSet):
    serializer_class = AddressSerializer
    permission_classes = [IsAuthenticated, IsOwnerOrReadOnly]
    pagination_class = None

    def get_queryset(self):
        return Address.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)

    @action(detail=True, methods=["post"])
    def set_default(self, request, pk=None):
        address = self.get_object()
        address.is_default = True
        address.save()
        return Response(AddressSerializer(address).data)


class FavoriteViewSet(viewsets.ModelViewSet):
    serializer_class = FavoriteSerializer
    permission_classes = [IsAuthenticated, IsOwnerOrReadOnly]
    pagination_class = None

    def get_queryset(self):
        return Favorite.objects.filter(user=self.request.user).select_related("restaurant")

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)

    @action(detail=False, methods=["post"])
    def toggle(self, request):
        restaurant_id = request.data.get("restaurant")
        favorite = Favorite.objects.filter(user=request.user, restaurant_id=restaurant_id).first()
        if favorite:
            favorite.delete()
            return Response({"favorited": False})
        serializer = self.get_serializer(data={"restaurant": restaurant_id})
        serializer.is_valid(raise_exception=True)
        serializer.save(user=request.user)
        return Response({"favorited": True, "favorite": serializer.data},
                        status=status.HTTP_201_CREATED)


class WalletView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        from orders.models import Order

        orders = Order.objects.filter(user=request.user).exclude(status__in=["cancelled"])
        paid = list(orders.exclude(status="cancelled").order_by("-placed_at")[:12])
        transactions = []
        for order in paid:
            transactions.append(
                {
                    "id": f"order-{order.id}",
                    "title": f"Order #{order.order_number}",
                    "subtitle": order.restaurant.name if order.restaurant_id else "Zomato order",
                    "amount": f"-{order.total}",
                    "direction": "debit",
                    "kind": "order",
                    "status": order.payment_status,
                    "at": order.placed_at,
                }
            )
            if order.status in ("cancelled", "refunded") and order.total:
                transactions.append(
                    {
                        "id": f"refund-{order.id}",
                        "title": "Refund credited",
                        "subtitle": f"Order #{order.order_number} cancelled",
                        "amount": f"+{order.total}",
                        "direction": "credit",
                        "kind": "refund",
                        "status": "credited",
                        "at": order.cancelled_at or order.placed_at,
                    }
                )
        transactions.sort(key=lambda t: t["at"], reverse=True)
        return Response(
            {
                "balance": str(request.user.wallet_balance),
                "loyalty_points": request.user.loyalty_points,
                "referral_code": request.user.referral_code,
                "total_orders": orders.count(),
                "total_spent": str(sum(o.total for o in orders) or 0),
                "transactions": [
                    {**t, "at": t["at"].isoformat() if t["at"] else ""} for t in transactions[:15]
                ],
            }
        )

    def post(self, request):
        """Top up the wallet only through a real gateway integration."""
        if not settings.DEBUG:
            return Response(
                {"detail": "Wallet top-up is unavailable until a real payment gateway is configured."},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        from decimal import Decimal

        amount = Decimal(str(request.data.get("amount", 0)))
        if amount <= 0 or amount > 10000:
            return Response({"detail": "Top-up must be between ₹1 and ₹10,000."},
                            status=status.HTTP_400_BAD_REQUEST)
        request.user.wallet_balance += amount
        request.user.save(update_fields=["wallet_balance"])
        return Response({"message": f"₹{amount} added to wallet.",
                         "balance": str(request.user.wallet_balance)})


@api_view(["GET"])
@permission_classes([AllowAny])
def check_phone(request):
    """Used by the legacy login screen to decide between signup and password."""
    if settings.EMAIL_ONLY_AUTH:
        raise Http404()
    phone = normalise_phone(request.query_params.get("phone", ""))
    user = User.objects.filter(phone=phone).first()
    return Response(
        {
            "phone": phone,
            "exists": bool(user),
            "has_password": bool(user and user.has_usable_password()),
            "name": user.name if user else None,
        }
    )


def _login_payload(request, user, created=False):
    return {
        "user": UserSerializer(user, context={"request": request}).data,
        "tokens": tokens_for(user),
        "is_new_user": created,
    }


def _resolve_email_user(request, email, name="", phone=""):
    """Find or create the account for an email login.

    In email-only mode a new account is created with ``phone=None``; no fake
    mobile number is generated. The legacy branch remains for local development
    and for the optional phone-based flows.
    """
    email = str(email).strip().lower()
    user = User.objects.filter(email__iexact=email).first()
    if user:
        return user, False, False

    if settings.EMAIL_ONLY_AUTH:
        user, created = User.objects.get_or_create(
            email=email,
            defaults={
                "phone": None,
                "name": name or email.split("@")[0].title(),
                "is_phone_verified": False,
            },
        )
        return user, created, False

    phone = normalise_phone(phone) if phone else ""
    if not phone:
        return None, False, True

    user, created = User.objects.get_or_create(
        phone=phone,
        defaults={
            "name": name or email.split("@")[0].title(),
            "email": email,
            "is_phone_verified": False,
        },
    )
    if not created and not user.email:
        user.email = email
        user.save(update_fields=["email"])
    return user, created, False

class EmailOTPRequestView(APIView):
    """Send a 6-digit login code to an email address (Gmail etc.)."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = EmailOTPRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        email = serializer.validated_data["email"].strip().lower()
        purpose = serializer.validated_data.get("purpose") or "login"

        otp = EmailOTP.issue(email, purpose, settings.OTP_TTL_SECONDS)
        if not send_otp_email(email, otp.code, purpose):
            # Do not leave a usable code behind when delivery failed.
            otp.is_used = True
            otp.save(update_fields=["is_used"])
            return Response(
                {
                    "detail": "Could not send the verification email. "
                    "Please check the email service configuration and try again."
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        data = {
            "message": f"Verification code sent to {email}",
            "email": email,
            "expires_in": settings.OTP_TTL_SECONDS,
            "existing_user": User.objects.filter(email__iexact=email).exists(),
        }
        if settings.OTP_DEBUG_RETURN:
            data["debug_otp"] = otp.code
        return Response(data)


class EmailOTPVerifyView(APIView):
    """Verify the emailed code and log in (creates the account if needed)."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = EmailOTPVerifySerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        email = data["email"].strip().lower()

        otp = EmailOTP.match(email, data["code"])
        if not otp:
            return Response({"detail": "Incorrect or expired code. Please try again."},
                            status=status.HTTP_400_BAD_REQUEST)

        user, created, needs_phone = _resolve_email_user(
            request, email, data.get("name", ""), data.get("phone", "")
        )
        if needs_phone:
            return Response(
                {
                    "needs_phone": True,
                    "detail": "Add your mobile number to finish creating the account.",
                    "email": email,
                },
                status=status.HTTP_200_OK,
            )

        if not user.is_active:
            return Response(
                {"detail": "This account is disabled. Contact support."},
                status=status.HTTP_403_FORBIDDEN,
            )

        password = data.get("password") or ""
        if password and not created and user.password and user.has_usable_password():
            return Response(
                {"detail": "This account already has a password. Use forgot password to change it."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        otp.consume()
        update_fields = ["email"]
        user.email = email
        if data.get("name") and not user.name:
            user.name = data["name"]
            update_fields.append("name")
        if password and (created or not user.password or not user.has_usable_password()):
            user.set_password(password)
            update_fields.append("password")
        user.save(update_fields=update_fields)
        touch_last_seen(user)

        payload = _login_payload(request, user, created)
        payload["is_new_user"] = created
        return Response(payload, status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


class EmailPasswordResetRequestView(APIView):
    """Send a reset code without revealing whether an account exists."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = EmailPasswordResetSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        email = serializer.validated_data["email"]
        user = User.objects.filter(email__iexact=email).first()
        data = {
            "message": "If an account exists for this email, a reset code has been sent.",
            "email": email,
            "expires_in": settings.OTP_TTL_SECONDS,
        }
        if user is None:
            return Response(data)

        otp = EmailOTP.issue(email, EmailOTP.Purpose.RESET, settings.OTP_TTL_SECONDS)
        if not send_otp_email(email, otp.code, "password reset"):
            otp.is_used = True
            otp.save(update_fields=["is_used"])
            return Response(
                {"detail": "Could not send the password reset email. Please try again."},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        if settings.OTP_DEBUG_RETURN:
            data["debug_otp"] = otp.code
        return Response(data)


class EmailPasswordResetConfirmView(APIView):
    """Verify a reset code and set a new password."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = EmailPasswordResetConfirmSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        email = data["email"]
        user = User.objects.filter(email__iexact=email).first()
        if user is None or not user.is_active:
            return Response(
                {"detail": "This reset link is invalid or has expired."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        otp = EmailOTP.verify(email, data["code"], purpose=EmailOTP.Purpose.RESET)
        if otp is None:
            return Response(
                {"detail": "Incorrect or expired reset code. Please request a new one."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        user.set_password(data["new_password"])
        user.save(update_fields=["password"])
        # A password reset invalidates every other outstanding reset code.
        EmailOTP.objects.filter(
            email=email, purpose=EmailOTP.Purpose.RESET, is_used=False
        ).update(is_used=True)
        return Response({"message": "Password updated. You can now log in."})


class GoogleLoginView(EmailOnlyAuthMixin, APIView):
    """Log in with a Google ID token obtained on the device."""

    permission_classes = [AllowAny]
    throttle_scope = "otp"

    def post(self, request):
        serializer = GoogleLoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        try:
            claims = verify_google_id_token(data["id_token"])
        except Exception as exc:  # invalid / expired / wrong audience
            return Response({"detail": f"Google sign-in failed: {exc}"},
                            status=status.HTTP_400_BAD_REQUEST)

        email = (claims.get("email") or "").strip().lower()
        if not email:
            return Response({"detail": "Google account has no email."},
                            status=status.HTTP_400_BAD_REQUEST)

        user, created, needs_phone = _resolve_email_user(
            request, email, data.get("name") or claims.get("name", ""), data.get("phone", "")
        )
        if needs_phone:
            return Response(
                {
                    "needs_phone": True,
                    "detail": "Add your mobile number to finish signing up with Google.",
                    "email": email,
                    "name": claims.get("name", ""),
                },
                status=status.HTTP_200_OK,
            )

        changed = []
        if data.get("name") and not user.name:
            user.name = data["name"]
            changed.append("name")
        if not user.email:
            user.email = email
            changed.append("email")
        if changed:
            user.save(update_fields=changed)
        touch_last_seen(user)

        return Response(_login_payload(request, user, created),
                        status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)
