"""Public marketing website for the project.

Routes
    /            → landing page (this file)
    /features/   → full feature list
    /download/   → APK download page
    /support/    → help + demo logins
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
            "The signed release build is ready to install "
            f"({_apk_size_label()}). It talks to this same server, so your cart, "
            "orders and account stay in sync with the web app."
        )
    else:
        message = (
            "The APK hasn’t been uploaded to this server yet. The web app below has "
            "every feature — or build the APK with "
            "flutter build apk --release --dart-define=API_BASE_URL=<this-server>/api/v1 "
            "and drop it into backend/downloads/zomato.apk."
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
                 "Your name, phone number, email (if you add one), saved addresses, cart, "
                 "orders and payment method labels. Nothing else."),
                ("Location",
                 "Used only to sort restaurants by distance and to detect your city. It is "
                 "never stored on the server beyond the address you save yourself."),
                ("Payments",
                 "This is a demo build: no real card data or UPI credentials are collected or "
                 "processed. Payment screens mark orders as paid locally."),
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
                ("Demo project",
                 "This is a portfolio clone built with Flutter and Django. It is not affiliated "
                 "with, endorsed by or connected to Zomato."),
                ("Accounts",
                 "Use the demo logins or create your own. Do not rely on the data — the database "
                 "can be reseeded at any time."),
                ("Orders and payments",
                 "Orders are simulated end-to-end, including riders and OTPs. No money moves."),
                ("Content",
                 "Restaurant names, dishes, prices and photos are fictional or placeholder assets."),
                ("Liability",
                 "Provided as-is, without warranty. Use it to learn, not to run a real business."),
            ],
        },
    )
