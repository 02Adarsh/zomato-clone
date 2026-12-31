"""Public app-version metadata for the Flutter in-app update flow.

The backend deliberately does not download or execute the APK. It only returns
release metadata; the app downloads the user-approved HTTPS URL itself.
"""
from __future__ import annotations

import json
import logging
import os
from pathlib import Path
from urllib.parse import urlsplit

from django.conf import settings
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

logger = logging.getLogger(__name__)


def _as_int(value, default: int) -> int:
    try:
        return max(0, int(value))
    except (TypeError, ValueError):
        return default


def _as_bool(value, default: bool = False) -> bool:
    if value is None:
        return default
    if isinstance(value, bool):
        return value
    return str(value).strip().lower() in {"1", "true", "yes", "on"}


def _release_metadata() -> dict:
    """Read deploy/app_version.json, with environment overrides for PaaS."""
    path = Path(settings.BASE_DIR) / "deploy" / "app_version.json"
    raw = {}
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(raw, dict):
            raw = {}
    except (FileNotFoundError, OSError, ValueError) as exc:
        logger.debug("Using default app update metadata: %s", exc)

    latest_version = str(
        os.environ.get("APP_LATEST_VERSION")
        or raw.get("version")
        or settings.APP_VERSION
    ).strip()
    latest_build = _as_int(
        os.environ.get("APP_LATEST_BUILD")
        or raw.get("build_number")
        or raw.get("build")
        or settings.APP_BUILD_NUMBER,
        settings.APP_BUILD_NUMBER,
    )

    # An explicitly present environment variable wins, including an empty
    # value (useful for disabling updates without editing the JSON file).
    if "APP_UPDATE_URL" in os.environ:
        raw_url = os.environ.get("APP_UPDATE_URL", "")
    else:
        raw_url = raw.get("apk_url") or raw.get("url") or settings.APP_UPDATE_URL
    raw_url = str(raw_url or "").strip()

    if "APP_UPDATE_NOTES" in os.environ:
        notes = os.environ.get("APP_UPDATE_NOTES", "")
    else:
        notes = raw.get("notes") or settings.APP_UPDATE_NOTES
    if "APP_UPDATE_MANDATORY" in os.environ:
        mandatory = _as_bool(os.environ.get("APP_UPDATE_MANDATORY"))
    else:
        mandatory = _as_bool(raw.get("mandatory"), settings.APP_UPDATE_MANDATORY)

    return {
        "version": latest_version,
        "build_number": latest_build,
        "url": raw_url,
        "notes": str(notes or ""),
        "mandatory": mandatory,
    }


def _safe_download_url(raw_url: str) -> str:
    """Only allow HTTPS in production; local HTTP is for DEBUG testing only."""
    if not raw_url:
        return ""
    parsed = urlsplit(raw_url)
    if parsed.scheme == "https" and parsed.netloc:
        return raw_url
    if settings.DEBUG and parsed.scheme == "http" and parsed.netloc:
        return raw_url
    logger.warning("Ignoring unsafe app update URL (HTTPS required in production)")
    return ""


class AppVersionView(APIView):
    """GET /api/v1/app/version/ — public, read-only update metadata."""

    authentication_classes = []
    permission_classes = [AllowAny]

    def get(self, request):
        release = _release_metadata()
        download_url = _safe_download_url(release["url"])
        data = {
            "app_name": "Zomato",
            "current_version": settings.APP_VERSION,
            "current_build": settings.APP_BUILD_NUMBER,
            "version": release["version"],
            "build_number": release["build_number"],
            "latest_version": release["version"],
            "latest_build": release["build_number"],
            "url": download_url,
            "apk_url": download_url,
            "download_url": download_url,
            "notes": release["notes"],
            "mandatory": release["mandatory"],
        }
        # Clients may ask the server to calculate the flag as well. The Flutter
        # client performs the same comparison locally using PackageInfo.
        if request.query_params.get("build") is not None:
            current_build = _as_int(request.query_params.get("build"), -1)
            data["update_available"] = (
                current_build >= 0
                and release["build_number"] > current_build
                and bool(download_url)
            )
        response = Response(data)
        response["Cache-Control"] = "no-cache"
        return response
