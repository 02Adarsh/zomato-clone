from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView, TokenVerifyView

from .views import (
    EmailOTPRequestView,
    EmailOTPVerifyView,
    EmailPasswordLoginView,
    EmailPasswordResetConfirmView,
    EmailPasswordResetRequestView,
    GoogleLoginView,
    LoginView,
    LogoutView,
    OTPRequestView,
    OTPVerifyView,
    RegisterView,
)

urlpatterns = [
    path("register/", RegisterView.as_view(), name="register"),
    path("login/", LoginView.as_view(), name="login"),
    path("otp/send/", OTPRequestView.as_view(), name="otp-send"),
    # Gmail / email OTP login
    path("email-otp/request/", EmailOTPRequestView.as_view(), name="email-otp-request"),
    path("email-otp/verify/", EmailOTPVerifyView.as_view(), name="email-otp-verify"),
    path("email-login/", EmailPasswordLoginView.as_view(), name="email-password-login"),
    path("password/forgot/", EmailPasswordResetRequestView.as_view(), name="password-reset-request"),
    path("password/reset/", EmailPasswordResetConfirmView.as_view(), name="password-reset-confirm"),
    # Google sign-in (ID token from the device)
    path("google/", GoogleLoginView.as_view(), name="google-login"),
    path("otp/verify/", OTPVerifyView.as_view(), name="otp-verify"),
    path("logout/", LogoutView.as_view(), name="logout"),
    path("token/refresh/", TokenRefreshView.as_view(), name="token-refresh"),
    path("token/verify/", TokenVerifyView.as_view(), name="token-verify"),
]
