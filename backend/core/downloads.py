"""Public download page for the Android build.

Drop the debug-signed test APK at `backend/downloads/zomato.apk` (see DEPLOY-RENDER.md)
and every user can install the app from https://<your-app>.onrender.com/download
"""
from pathlib import Path

from django.conf import settings
from django.http import FileResponse, HttpResponse
from django.views.decorators.http import require_GET

APK_DIR = Path(settings.BASE_DIR) / "downloads"
APK_PATH = APK_DIR / "zomato.apk"

_PAGE = """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Download Zomato Clone</title>
  <style>
    *{{box-sizing:border-box}}
    body{{margin:0;font-family:-apple-system,Segoe UI,Roboto,sans-serif;background:#fff;
         color:#1c1c1c}}
    .hero{{background:linear-gradient(160deg,#1d1240,#2a1b4a 55%,#e23744);
           color:#fff;padding:48px 22px 40px;text-align:center}}
    .logo{{width:84px;height:84px;border-radius:24px;background:#e23744;margin:0 auto 18px;
           display:flex;align-items:center;justify-content:center;font-size:40px;
           box-shadow:0 12px 30px rgba(0,0,0,.35)}}
    h1{{margin:0 0 8px;font-size:26px}}
    p{{margin:0;opacity:.85;font-size:14.5px;line-height:1.5}}
    .wrap{{max-width:560px;margin:0 auto;padding:26px 22px 60px}}
    .btn{{display:block;text-align:center;background:#e23744;color:#fff;text-decoration:none;
          font-weight:800;padding:16px;border-radius:14px;margin:22px 0 10px;font-size:16px}}
    .btn.ghost{{background:#fff;color:#e23744;border:1.5px solid #e23744}}
    ol{{padding-left:20px;line-height:1.9;font-size:14.5px}}
    code{{background:#f4f4f4;padding:2px 6px;border-radius:6px;font-size:13px}}
    .muted{{color:#7a7a7a;font-size:13px;margin-top:18px}}
  </style>
</head>
<body>
  <div class="hero">
    <div class="logo">🍽️</div>
    <h1>Zomato Clone for Android</h1>
    <p>Order food, track it live, and manage everything from the admin panel.</p>
  </div>
  <div class="wrap">
    {body}
    <a class="btn ghost" href="/">Open the web app</a>
    <a class="btn ghost" href="/admin/">Open the admin panel</a>
  </div>
</body>
</html>
"""


@require_GET
def download(request):
    if APK_PATH.exists():
        response = FileResponse(
            open(APK_PATH, "rb"),
            content_type="application/vnd.android.package-archive",
            as_attachment=True,
            filename="zomato-clone.apk",
        )
        response["Content-Length"] = str(APK_PATH.stat().st_size)
        return response

    body = """
    <h2 style="font-size:19px;margin:0 0 10px">APK not uploaded yet</h2>
    <p>The backend is live — build the app and drop the file in place:</p>
    <ol>
      <li><code>cd mobile</code></li>
      <li><code>flutter build apk --release --dart-define=API_BASE_URL=https://&lt;your-app&gt;.onrender.com/api/v1</code></li>
      <li>Copy <code>build/app/outputs/flutter-apk/app-release.apk</code>
          to <code>backend/downloads/zomato.apk</code></li>
      <li>Commit + push → this page starts serving the APK</li>
    </ol>
    <p class="muted">The same file works on any Android phone (8.0+).</p>
    """
    return HttpResponse(
        _PAGE.format(body=body),
        content_type="text/html; charset=utf-8",
        status=200,
    )
