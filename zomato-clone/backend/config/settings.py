"""
Django settings for the Zomato Clone project.
Configuration is environment-driven so the same code runs locally on SQLite
and in production on PostgreSQL + S3/WhiteNoise.
"""
from datetime import timedelta
from pathlib import Path
import os

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


def env(key, default=None):
    return os.environ.get(key, default)


def env_bool(key, default=False):
    return str(os.environ.get(key, default)).lower() in {"1", "true", "yes", "on"}


def env_list(key, default=""):
    raw = os.environ.get(key, default)
    return [item.strip() for item in raw.split(",") if item.strip()]


SECRET_KEY = env("SECRET_KEY", "dev-only-insecure-key-change-me-32bytes")
DEBUG = env_bool("DEBUG", True)
ALLOWED_HOSTS = env_list("ALLOWED_HOSTS", "*")

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    # third party
    "rest_framework",
    "rest_framework_simplejwt",
    "corsheaders",
    "django_filters",
    "drf_spectacular",
    # local
    "core",
    "accounts",
    "restaurants",
    "orders",
    "reviews",
    "promotions",
    "delivery",
    "notifications",
    "payments",
    "growth",
]

MIDDLEWARE = [
    "corsheaders.middleware.CorsMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [BASE_DIR / "templates"],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"
ASGI_APPLICATION = "config.asgi.application"

# ---------------------------------------------------------------- database
def _database_url(url: str) -> dict:
    """Parse DATABASE_URL (Render/Heroku style) without extra packages."""
    from urllib.parse import urlparse, unquote

    parsed = urlparse(url)
    engine = "django.db.backends.postgresql" if parsed.scheme.startswith("postgres") else \
        "django.db.backends.sqlite3"
    if engine.endswith("sqlite3"):
        return {"ENGINE": engine, "NAME": parsed.path or "db.sqlite3"}
    return {
        "ENGINE": engine,
        "NAME": unquote(parsed.path.lstrip("/")),
        "USER": unquote(parsed.username or ""),
        "PASSWORD": unquote(parsed.password or ""),
        "HOST": parsed.hostname or "",
        "PORT": str(parsed.port or 5432),
        "CONN_MAX_AGE": 60,
    }


if env("DATABASE_URL", ""):
    DATABASES = {"default": _database_url(env("DATABASE_URL", ""))}
elif env("DB_ENGINE", "sqlite") == "postgres":
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.postgresql",
            "NAME": env("DB_NAME", "zomato"),
            "USER": env("DB_USER", "zomato"),
            "PASSWORD": env("DB_PASSWORD", "zomato"),
            "HOST": env("DB_HOST", "localhost"),
            "PORT": env("DB_PORT", "5432"),
            "CONN_MAX_AGE": 60,
        }
    }
else:
    DATABASES = {
        "default": {
            "ENGINE": "django.db.backends.sqlite3",
            "NAME": BASE_DIR / "db.sqlite3",
        }
    }

AUTH_USER_MODEL = "accounts.User"

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "en-in"
TIME_ZONE = "Asia/Kolkata"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
# Website screenshots / logo live in backend/static/site/
STATICFILES_DIRS = [BASE_DIR / "static"]
MEDIA_URL = "media/"
MEDIA_ROOT = BASE_DIR / "media"

STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {"BACKEND": "whitenoise.storage.CompressedManifestStaticFilesStorage"},
}

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# ---------------------------------------------------------------- DRF / JWT
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": ("rest_framework.permissions.IsAuthenticatedOrReadOnly",),
    "DEFAULT_FILTER_BACKENDS": (
        "django_filters.rest_framework.DjangoFilterBackend",
        "rest_framework.filters.SearchFilter",
        "rest_framework.filters.OrderingFilter",
    ),
    "DEFAULT_PAGINATION_CLASS": "core.pagination.StandardResultsPagination",
    "PAGE_SIZE": 20,
    "DEFAULT_THROTTLE_CLASSES": (
        "rest_framework.throttling.ScopedRateThrottle",
    ),
    "DEFAULT_THROTTLE_RATES": {"otp": "10/min", "anon": "240/min", "user": "1000/hour"},
    "DEFAULT_SCHEMA_CLASS": "drf_spectacular.openapi.AutoSchema",
    "EXCEPTION_HANDLER": "core.exceptions.api_exception_handler",
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=int(env("JWT_ACCESS_MINUTES", "120"))),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=int(env("JWT_REFRESH_DAYS", "30"))),
    "ROTATE_REFRESH_TOKENS": True,
    "BLACKLIST_AFTER_ROTATION": False,
    "UPDATE_LAST_LOGIN": True,
    "AUTH_HEADER_TYPES": ("Bearer",),
    "USER_ID_FIELD": "id",
    "USER_ID_CLAIM": "user_id",
}

SPECTACULAR_SETTINGS = {
    "TITLE": "Zomato Clone API",
    "DESCRIPTION": "Food delivery platform API: auth, restaurants, menus, cart, orders, payments, delivery tracking, reviews and offers.",
    "VERSION": "1.0.0",
    "SERVE_INCLUDE_SCHEMA": False,
    "COMPONENT_SPLIT_REQUEST": True,
}

# ---------------------------------------------------------------- CORS
CORS_ALLOW_ALL_ORIGINS = DEBUG
CORS_ALLOWED_ORIGINS = env_list("CORS_ALLOWED_ORIGINS", "http://localhost:3000")
CORS_ALLOW_CREDENTIALS = True
CSRF_TRUSTED_ORIGINS = env_list("CSRF_TRUSTED_ORIGINS", "http://localhost:8000")

# --- Render.com (or any PaaS) -------------------------------------------
RENDER_HOST = env("RENDER_EXTERNAL_HOSTNAME", "")
if RENDER_HOST:
    ALLOWED_HOSTS = list({*ALLOWED_HOSTS, RENDER_HOST, f".{RENDER_HOST}"})
    CSRF_TRUSTED_ORIGINS = list({*CSRF_TRUSTED_ORIGINS, f"https://{RENDER_HOST}"})
    CORS_ALLOWED_ORIGINS = list({*CORS_ALLOWED_ORIGINS, f"https://{RENDER_HOST}"})
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
    USE_X_FORWARDED_HOST = True

# ---------------------------------------------------------------- platform
# Business rules used by the order pricing engine (all in INR).
DELIVERY_FEE_DEFAULT = 29
PACKAGING_CHARGE_DEFAULT = 20
TAX_PERCENT = 5
FREE_DELIVERY_ABOVE = 499
# Zomato charges a per-order platform fee that funds targeted discounts; the real
# app moved to ₹14.90/order through FY26, so the clone mirrors that.
PLATFORM_FEE = 14.90
RAIN_FEE = 9
SURGE_FEE = 15
GOLD_FREE_DELIVERY_ABOVE = 99

# Growth surfaces
BUDGET_MEAL_CAP = 250
REFERRAL_REWARD = 100
REFEREE_REWARD = 100
DINING_SLOT_CAPACITY = 6
DINING_COVER_CHARGE = 0
GIFT_CARD_MIN = 100
HEALTHY_CALORIE_LIMIT = 550
MAX_DELIVERY_RADIUS_KM = float(env("MAX_DELIVERY_RADIUS_KM", "12"))

# Authentication mode. Production is always email-only, even if an old
# environment file accidentally sets EMAIL_ONLY_AUTH=0. Local DEBUG may keep
# the older phone/Google flows available for development.
EMAIL_ONLY_AUTH = (not DEBUG) or env_bool("EMAIL_ONLY_AUTH", False)

# OTP / SMS gateway. A debug code is never exposed by a production (DEBUG=0)
# server, even if an old environment variable accidentally says otherwise.
OTP_LENGTH = 6
OTP_TTL_SECONDS = 300
OTP_DEBUG_RETURN = env_bool("OTP_DEBUG_RETURN", DEBUG) and DEBUG
SMS_BACKEND = env("SMS_BACKEND", "console")

# ---- App version / in-app updates -------------------------------------
# The Flutter app reads its installed version with package_info_plus. These
# values describe the release that the backend should offer to older builds.
# Set APP_UPDATE_URL to an HTTPS APK URL when a newer release is ready.
APP_VERSION = env("APP_VERSION", "1.0.0")
APP_BUILD_NUMBER = int(env("APP_BUILD_NUMBER", "1"))
APP_UPDATE_URL = env("APP_UPDATE_URL", "")
APP_UPDATE_NOTES = env("APP_UPDATE_NOTES", "")
APP_UPDATE_MANDATORY = env_bool("APP_UPDATE_MANDATORY", False)

# ---- Email OTP (Brevo SMTP / any SMTP provider) ------------------------
# In DEBUG the code is printed in the runserver window (console backend).
# For Brevo set these Render environment variables:
#   EMAIL_HOST=smtp-relay.brevo.com
#   EMAIL_PORT=587
#   EMAIL_USE_TLS=1
#   EMAIL_HOST_USER=<Brevo SMTP login>
#   EMAIL_HOST_PASSWORD=<Brevo SMTP key>
#   DEFAULT_FROM_EMAIL=<verified sender email>
EMAIL_HOST = env("EMAIL_HOST", "")
EMAIL_PORT = int(env("EMAIL_PORT", "587"))
EMAIL_USE_TLS = env_bool("EMAIL_USE_TLS", True)
EMAIL_HOST_USER = env("EMAIL_HOST_USER", "")
EMAIL_HOST_PASSWORD = env("EMAIL_HOST_PASSWORD", "")
EMAIL_CONFIGURED = bool(EMAIL_HOST and EMAIL_HOST_USER and EMAIL_HOST_PASSWORD)
DEFAULT_FROM_EMAIL = (
    env("DEFAULT_FROM_EMAIL")
    or EMAIL_HOST_USER
    or "Zomato Clone <no-reply@zomatoclone.local>"
)
if EMAIL_HOST:
    EMAIL_BACKEND = "django.core.mail.backends.smtp.EmailBackend"
elif DEBUG:
    EMAIL_BACKEND = "django.core.mail.backends.console.EmailBackend"
else:
    EMAIL_BACKEND = "django.core.mail.backends.locmem.EmailBackend"

# ---- Google sign-in ----------------------------------------------------
# Web/Android OAuth client id from Google Cloud Console. Leave empty to accept
# any Google token (dev only).
GOOGLE_CLIENT_ID = env("GOOGLE_CLIENT_ID", "")  # console | msg91 | twilio

# Payments
PAYMENT_GATEWAY = env("PAYMENT_GATEWAY", "mock")  # mock | razorpay | stripe
RAZORPAY_KEY_ID = env("RAZORPAY_KEY_ID", "")
RAZORPAY_KEY_SECRET = env("RAZORPAY_KEY_SECRET", "")
STRIPE_SECRET_KEY = env("STRIPE_SECRET_KEY", "")
CURRENCY = "INR"

# Push notifications (FCM)
FCM_SERVER_KEY = env("FCM_SERVER_KEY", "")

LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "formatters": {"simple": {"format": "[{levelname}] {asctime} {name}: {message}", "style": "{"}},
    "handlers": {"console": {"class": "logging.StreamHandler", "formatter": "simple"}},
    "root": {"handlers": ["console"], "level": "INFO"},
}
