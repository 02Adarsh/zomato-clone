from django.core import mail
from django.core.cache import cache
from django.test import TestCase, override_settings

from accounts.models import EmailOTP, User


@override_settings(
    DEBUG=True,
    EMAIL_ONLY_AUTH=True,
    OTP_DEBUG_RETURN=False,
    EMAIL_BACKEND="django.core.mail.backends.locmem.EmailBackend",
    EMAIL_CONFIGURED=False,
)
class EmailOnlyAuthTests(TestCase):
    def test_email_signup_creates_account_without_phone(self):
        response = self.client.post(
            "/api/v1/auth/email-otp/request/",
            {"email": "Owner@Example.com"},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertNotIn("debug_otp", response.json())
        self.assertEqual(len(mail.outbox), 1)

        otp = EmailOTP.objects.get(email="owner@example.com")
        response = self.client.post(
            "/api/v1/auth/email-otp/verify/",
            {"email": "owner@example.com", "code": otp.code},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        user = User.objects.get(email="owner@example.com")
        self.assertIsNone(user.phone)
        self.assertTrue(response.json()["is_new_user"])

    def test_legacy_login_endpoints_are_disabled(self):
        requests = [
            ("/api/v1/auth/otp/send/", {"phone": "9999999999"}),
            ("/api/v1/auth/otp/verify/", {"phone": "9999999999", "code": "123456"}),
            ("/api/v1/auth/login/", {"phone": "9999999999", "password": "x"}),
            ("/api/v1/auth/register/", {"phone": "9999999999"}),
            ("/api/v1/auth/google/", {"id_token": "x"}),
        ]
        for path, payload in requests:
            with self.subTest(path=path):
                response = self.client.post(path, payload, content_type="application/json")
                self.assertEqual(response.status_code, 404)
        response = self.client.get("/api/v1/auth/check-phone/?phone=9999999999")
        self.assertEqual(response.status_code, 404)

    @override_settings(DEBUG=False, EMAIL_CONFIGURED=False)
    def test_failed_delivery_returns_503_and_invalidates_otp(self):
        response = self.client.post(
            "/api/v1/auth/email-otp/request/",
            {"email": "nobody@example.com"},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 503)
        self.assertNotIn("debug_otp", response.json())
        self.assertTrue(EmailOTP.objects.get(email="nobody@example.com").is_used)

    def test_email_superuser_has_no_phone(self):
        user = User.objects.create_superuser(
            email="admin@example.com", name="Owner", password="strong-password"
        )
        self.assertIsNone(user.phone)
        self.assertTrue(user.is_superuser)
        self.assertTrue(user.is_staff)
        self.assertEqual(User.objects.get_by_natural_key("ADMIN@example.com"), user)


@override_settings(
    DEBUG=True,
    EMAIL_ONLY_AUTH=True,
    OTP_DEBUG_RETURN=True,
    EMAIL_BACKEND="django.core.mail.backends.locmem.EmailBackend",
    EMAIL_CONFIGURED=False,
)
class EmailPasswordAuthTests(TestCase):
    def setUp(self):
        # Scoped throttles use the shared test cache; keep each test isolated.
        cache.clear()

    def test_email_password_login_returns_jwt(self):
        User.objects.create_user(
            email="password@example.com",
            name="Password User",
            password="Strong-pass-2026!",
        )
        response = self.client.post(
            "/api/v1/auth/email-login/",
            {"email": "PASSWORD@example.com", "password": "Strong-pass-2026!"},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertIn("access", response.json()["tokens"])
        self.assertEqual(response.json()["user"]["email"], "password@example.com")

    def test_wrong_password_is_generic_401(self):
        User.objects.create_user(
            email="wrong@example.com", name="Wrong", password="Strong-pass-2026!"
        )
        response = self.client.post(
            "/api/v1/auth/email-login/",
            {"email": "wrong@example.com", "password": "not-the-password"},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.json()["code"], "invalid_credentials")

    def test_otp_signup_can_choose_password(self):
        requested = self.client.post(
            "/api/v1/auth/email-otp/request/",
            {"email": "new-password@example.com"},
            content_type="application/json",
        )
        self.assertEqual(requested.status_code, 200)
        response = self.client.post(
            "/api/v1/auth/email-otp/verify/",
            {
                "email": "new-password@example.com",
                "code": requested.json()["debug_otp"],
                "password": "Strong-pass-2026!",
            },
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        user = User.objects.get(email="new-password@example.com")
        self.assertTrue(user.check_password("Strong-pass-2026!"))
        login = self.client.post(
            "/api/v1/auth/email-login/",
            {"email": user.email, "password": "Strong-pass-2026!"},
            content_type="application/json",
        )
        self.assertEqual(login.status_code, 200)

    def test_password_reset_uses_email_otp(self):
        user = User.objects.create_user(
            email="reset@example.com", name="Reset", password="Old-strong-pass-2026!"
        )
        requested = self.client.post(
            "/api/v1/auth/password/forgot/",
            {"email": user.email},
            content_type="application/json",
        )
        self.assertEqual(requested.status_code, 200)
        reset = self.client.post(
            "/api/v1/auth/password/reset/",
            {
                "email": user.email,
                "code": requested.json()["debug_otp"],
                "new_password": "New-strong-pass-2026!",
            },
            content_type="application/json",
        )
        self.assertEqual(reset.status_code, 200)
        user.refresh_from_db()
        self.assertTrue(user.check_password("New-strong-pass-2026!"))
        old_login = self.client.post(
            "/api/v1/auth/email-login/",
            {"email": user.email, "password": "Old-strong-pass-2026!"},
            content_type="application/json",
        )
        self.assertEqual(old_login.status_code, 401)
