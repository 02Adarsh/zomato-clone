import logging

from django.conf import settings
from django.utils import timezone

logger = logging.getLogger(__name__)


def normalise_phone(raw):
    digits = "".join(ch for ch in str(raw or "") if ch.isdigit())
    return digits[-10:] if len(digits) >= 10 else digits


def send_sms(phone, message):
    """Pluggable SMS delivery. Console backend logs the message in development."""
    backend = settings.SMS_BACKEND
    if backend == "console" or settings.DEBUG:
        logger.info("[SMS:%s] to %s -> %s", backend, phone, message)
        return {"sent": True, "backend": "console"}
    # Hook your provider here (MSG91 / Twilio) using settings credentials.
    logger.warning("SMS_BACKEND=%s not configured; message dropped", backend)
    return {"sent": False, "backend": backend}


def send_otp_sms(phone, code, purpose="login"):
    body = f"{code} is your Zomato Clone verification code for {purpose}. Valid for 5 minutes. Do not share it."
    return send_sms(phone, body)


def touch_last_seen(user):
    user.last_seen = timezone.now()
    user.save(update_fields=["last_seen"])


def send_otp_email(email, code, purpose="login"):
    """Send the login OTP by email.

    Uses Django's configured EMAIL_BACKEND: in development that is the console
    backend (the code is printed in the runserver window), and in production set
    EMAIL_HOST / EMAIL_HOST_USER / EMAIL_HOST_PASSWORD to send for real over SMTP.
    """
    from django.conf import settings
    from django.core.mail import send_mail

    subject = f"{code} is your Zomato Clone login code"
    message = (
        f"Hi,\n\n{code} is your Zomato Clone verification code for {purpose}.\n"
        "It is valid for 5 minutes. Do not share it with anyone.\n\n"
        "If you did not request this, ignore this email.\n"
    )
    try:
        send_mail(
            subject,
            message,
            getattr(settings, "DEFAULT_FROM_EMAIL", "no-reply@zomatoclone.local"),
            [email],
            fail_silently=True,
        )
        return True
    except Exception:  # pragma: no cover - never block login on mail trouble
        return False


def verify_google_id_token(id_token):
    """Validate a Google ID token and return its claims.

    Tries the official `google-auth` library first (offline signature check)
    and falls back to Google's tokeninfo endpoint.
    """
    from django.conf import settings

    client_id = getattr(settings, "GOOGLE_CLIENT_ID", "") or ""

    try:  # pragma: no cover - preferred path when google-auth is installed
        from google.oauth2 import id_token as google_id_token
        from google.auth.transport import requests as google_requests

        claims = google_id_token.verify_oauth2_token(
            id_token, google_requests.Request(), client_id or None
        )
        return claims
    except Exception:
        pass

    import json
    import urllib.request

    url = "https://oauth2.googleapis.com/tokeninfo?id_token=" + str(id_token)
    with urllib.request.urlopen(url, timeout=10) as response:
        claims = json.loads(response.read().decode())

    if client_id and claims.get("aud") != client_id:
        raise ValueError("Google token audience mismatch")
    if str(claims.get("email_verified", "true")).lower() not in ("true", "1"):
        raise ValueError("Google email is not verified")
    return claims
