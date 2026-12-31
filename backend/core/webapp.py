"""Serves the compiled Flutter web build from Django so the app and the API
share one origin (no CORS, no mixed content, and the live preview just works).

    cd mobile && flutter build web --release --web-renderer html --base-href /app/ --dart-define=EMAIL_ONLY_AUTH=true
    cp -r mobile/build/web backend/webapp
"""
import mimetypes
from pathlib import Path

from django.conf import settings
from django.http import FileResponse, Http404, HttpResponse

WEBAPP_DIR = Path(settings.BASE_DIR) / "webapp"


def _resolve(path: str) -> Path | None:
    candidate = (WEBAPP_DIR / path.lstrip("/")).resolve()
    try:
        candidate.relative_to(WEBAPP_DIR.resolve())
    except ValueError:
        return None  # path traversal attempt
    if candidate.is_file():
        return candidate
    return None


def index(request):
    index_file = WEBAPP_DIR / "index.html"
    if not index_file.exists():
        return HttpResponse(
            "<h1>Flutter web build not found</h1>"
            "<p>Run <code>cd mobile &amp;&amp; flutter build web --release --web-renderer html</code> "
            "then <code>cp -r mobile/build/web backend/webapp</code>.</p>",
            status=503,
            content_type="text/html",
        )
    return FileResponse(open(index_file, "rb"), content_type="text/html")


def asset(request, path):
    file_path = _resolve(path)
    if not file_path:
        # SPA fallback: unknown non-asset routes render the app shell.
        if not path.startswith(("assets/", "canvaskit/", "icons/")):
            return index(request)
        raise Http404(path)
    content_type, _ = mimetypes.guess_type(str(file_path))
    response = FileResponse(open(file_path, "rb"), content_type=content_type or "application/octet-stream")
    if path == "flutter_service_worker.js":
        response["Cache-Control"] = "no-cache"
    return response
