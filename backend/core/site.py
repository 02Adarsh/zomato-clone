"""Public marketing website for the project.

Routes
    /            → landing page (this file)
    /features/   → full feature list
    /download/   → APK download page
    /support/    → email-login help + troubleshooting
    /privacy/    → privacy policy
    /terms/      → terms of use
    /app/…       → the actual Flutter web app (see core.webapp)
"""
from pathlib import Path

from django.conf import settings
from django.http import FileResponse, Http404
from django.shortcuts import render
from django.views.decorators.http import require_GET

APK_PATH = Path(settings.BASE_DIR) / "downloads" / "zomato.apk"


@require_GET
def home(request):
    return render(request, "site/home.html")


@require_GET
def features(request):
    return render(request, "site/features.html")


def _apk_size_label() -> str:
    if not APK_PATH.exists():
        return ""
    size = APK_PATH.stat().st_size / (1024 * 1024)
    return f"{size:.1f} MB"


@require_GET
def download(request):
    ready = APK_PATH.exists()
    if ready:
        message = (
            "The Android test APK is ready to install "
            f"({_apk_size_label()}). It is debug-signed for testing; use the "
            "in-app Server switcher to choose your backend."
        )
    else:
        message = (
            "The Android release is not available from this deployment. "
            "Use the web app below; the same account and orders stay in sync."
        )
    return render(
        request,
        "site/download.html",
        {"apk_ready": ready, "apk_message": message, "apk_size": _apk_size_label()},
    )


@require_GET
def download_file(request):
    if not APK_PATH.exists():
        raise Http404("APK not uploaded yet")
    response = FileResponse(
        open(APK_PATH, "rb"),
        content_type="application/vnd.android.package-archive",
        as_attachment=True,
        filename="zomato-clone.apk",
    )
    response["Content-Length"] = str(APK_PATH.stat().st_size)
    return response


@require_GET
def support(request):
    return render(request, "site/support.html")


@require_GET
def privacy(request):
    return render(
        request,
        "site/legal.html",
        {
            "heading": "Privacy policy",
            "sections": [
                ("What we store",
                 "Your name, email, phone number if you choose to add one, saved addresses, "
                 "cart, orders and payment method labels."),
                ("Location",
                 "Used only to sort restaurants by distance and to detect your city. It is "
                 "never stored on the server beyond the address you save yourself."),
                ("Payments",
                 "Payment details are handled by the configured payment provider. The app does "
                 "not store card or UPI credentials."),
                ("Deleting your data",
                 "Ask the admin to delete your account, or remove the user in the Django admin — "
                 "orders and addresses cascade with it."),
                ("Third parties",
                 "No analytics, no ad SDKs, no data sold. Map tiles come from OpenStreetMap."),
            ],
        },
    )


@require_GET
def terms(request):
    return render(
        request,
        "site/legal.html",
        {
            "heading": "Terms of use",
            "sections": [
                ("About this service",
                 "This food-delivery service is built with Flutter and Django. It is not affiliated "
                 "with, endorsed by or connected to Zomato."),
                ("Accounts",
                 "Sign in with your email and verification code. Keep your verification codes and admin "
                 "credentials private."),
                ("Orders and payments",
                 "Order status and payment are handled by the configured backend services. "
                 "Review the order details and payment provider terms before paying."),
                ("Content",
                 "Restaurant names, dishes, prices and photos are managed by the service administrator."),
                ("Liability",
                 "Provided as-is, without warranty. Review restaurant, order and payment details "
                 "before placing an order."),
            ],
        },
    )
