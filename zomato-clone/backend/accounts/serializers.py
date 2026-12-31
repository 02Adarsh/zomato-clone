from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password as django_validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from rest_framework import serializers
from rest_framework_simplejwt.tokens import RefreshToken

from .models import Address, Favorite
from .services import normalise_phone

User = get_user_model()


def tokens_for(user):
    refresh = RefreshToken.for_user(user)
    refresh["role"] = user.role
    refresh["name"] = user.name
    return {"refresh": str(refresh), "access": str(refresh.access_token)}


class UserSerializer(serializers.ModelSerializer):
    avatar_url = serializers.SerializerMethodField()
    default_address = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = (
            "id", "phone", "email", "name", "role", "avatar", "avatar_url",
            "is_phone_verified", "wallet_balance", "loyalty_points", "referral_code",
            "fcm_token", "date_joined", "default_address",
        )
        read_only_fields = ("id", "phone", "role", "is_phone_verified", "wallet_balance",
                            "loyalty_points", "referral_code", "date_joined")
        extra_kwargs = {"avatar": {"write_only": True, "required": False}}

    def get_avatar_url(self, obj):
        if not obj.avatar:
            return None
        request = self.context.get("request")
        url = obj.avatar.url
        return request.build_absolute_uri(url) if request else url

    def get_default_address(self, obj):
        address = obj.addresses.filter(is_default=True).first() or obj.addresses.first()
        return AddressSerializer(address).data if address else None


class RegisterSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=15)
    name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    email = serializers.EmailField(required=False, allow_blank=True, allow_null=True)
    password = serializers.CharField(min_length=6, write_only=True, required=False, allow_blank=True)
    role = serializers.ChoiceField(choices=["customer", "restaurant", "delivery"], required=False)
    referral_code = serializers.CharField(required=False, allow_blank=True)

    def validate_phone(self, value):
        phone = normalise_phone(value)
        if len(phone) != 10:
            raise serializers.ValidationError("Enter a valid 10-digit mobile number.")
        if User.objects.filter(phone=phone).exists():
            raise serializers.ValidationError("An account with this number already exists. Please log in.")
        return phone

    def validate_email(self, value):
        if value and User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("This email is already registered.")
        return value

    @transaction.atomic
    def create(self, validated_data):
        referral = validated_data.pop("referral_code", "")
        password = validated_data.pop("password", None)
        user = User.objects.create_user(password=password or None, **validated_data)
        if referral:
            referrer = User.objects.filter(referral_code__iexact=referral).first()
            if referrer:
                user.referred_by = referrer
                user.wallet_balance = 100
                referrer.wallet_balance = (referrer.wallet_balance or 0) + 100
                referrer.save(update_fields=["wallet_balance"])
                user.save(update_fields=["referred_by", "wallet_balance"])
        return user


class OTPRequestSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=15)
    purpose = serializers.ChoiceField(choices=["login", "signup"], default="login")

    def validate_phone(self, value):
        phone = normalise_phone(value)
        if len(phone) != 10:
            raise serializers.ValidationError("Enter a valid 10-digit mobile number.")
        return phone


class OTPVerifySerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=15)
    code = serializers.CharField(max_length=8)
    name = serializers.CharField(max_length=120, required=False, allow_blank=True)

    def validate_phone(self, value):
        return normalise_phone(value)


class LoginSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=15)
    password = serializers.CharField(write_only=True)

    def validate_phone(self, value):
        return normalise_phone(value)


class EmailPasswordLoginSerializer(serializers.Serializer):
    """Email + password login; OTP remains available for passwordless users."""

    email = serializers.EmailField()
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    def validate_email(self, value):
        return value.strip().lower()


class EmailPasswordResetSerializer(serializers.Serializer):
    email = serializers.EmailField()

    def validate_email(self, value):
        return value.strip().lower()


class EmailPasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    code = serializers.CharField(max_length=8)
    new_password = serializers.CharField(
        min_length=6, write_only=True, trim_whitespace=False
    )

    def validate_email(self, value):
        return value.strip().lower()

    def validate_new_password(self, value):
        try:
            django_validate_password(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages)
        return value


class AddressSerializer(serializers.ModelSerializer):
    full_address = serializers.ReadOnlyField()

    class Meta:
        model = Address
        fields = (
            "id", "label", "receiver_name", "receiver_phone", "line1", "line2",
            "city", "state", "pincode", "latitude", "longitude", "is_default",
            "full_address", "created_at",
        )
        read_only_fields = ("id", "created_at")

    def validate(self, attrs):
        user = self.context["request"].user
        if self.instance is None and user.addresses.count() >= 10:
            raise serializers.ValidationError("You can save up to 10 addresses.")
        return attrs


class FavoriteSerializer(serializers.ModelSerializer):
    restaurant_name = serializers.CharField(source="restaurant.name", read_only=True)
    restaurant_slug = serializers.CharField(source="restaurant.slug", read_only=True)
    restaurant_image = serializers.SerializerMethodField()
    restaurant_rating = serializers.DecimalField(
        source="restaurant.rating", max_digits=3, decimal_places=1, read_only=True
    )

    class Meta:
        model = Favorite
        fields = ("id", "restaurant", "restaurant_name", "restaurant_slug",
                  "restaurant_image", "restaurant_rating", "created_at")
        read_only_fields = ("id", "created_at")

    def get_restaurant_image(self, obj):
        image = obj.restaurant.cover_image
        if not image:
            return None
        request = self.context.get("request")
        return request.build_absolute_uri(image.url) if request else image.url


class EmailOTPRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()
    purpose = serializers.ChoiceField(
        choices=["login", "signup"], required=False, default="login"
    )


class EmailOTPVerifySerializer(serializers.Serializer):
    email = serializers.EmailField()
    code = serializers.CharField(max_length=8)
    name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    # A new email account can optionally choose a password during OTP signup.
    # Existing accounts must use the password-reset flow to change one.
    password = serializers.CharField(
        required=False, allow_blank=True, min_length=6,
        write_only=True, trim_whitespace=False,
    )
    # Optional only for legacy local development; email-only production does not
    # require or generate a phone number.
    phone = serializers.CharField(max_length=15, required=False, allow_blank=True)

    def validate_email(self, value):
        return value.strip().lower()

    def validate_password(self, value):
        if not value:
            return value
        try:
            django_validate_password(value)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(exc.messages)
        return value


class GoogleLoginSerializer(serializers.Serializer):
    id_token = serializers.CharField()
    phone = serializers.CharField(max_length=15, required=False, allow_blank=True)
    name = serializers.CharField(max_length=120, required=False, allow_blank=True)
    role = serializers.ChoiceField(
        choices=["customer", "restaurant", "delivery"], required=False
    )
