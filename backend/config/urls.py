from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path, re_path
from django.views.static import serve
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView

from core import site as website
from core import webapp
from core.app_updates import AppVersionView
from core.views import health_check, reverse_geocode

api_patterns = [
    path("auth/", include("accounts.urls_auth")),
    path("", include("accounts.urls")),
    path("", include("restaurants.urls")),
    path("", include("orders.urls")),
    path("", include("reviews.urls")),
    path("", include("promotions.urls")),
    path("", include("delivery.urls")),
    path("", include("notifications.urls")),
    path("", include("payments.urls")),
    path("", include("growth.urls")),
]

urlpatterns = [
    path("admin/", admin.site.urls),
    path("api/v1/health/", health_check, name="health"),
    path("api/v1/geo/reverse/", reverse_geocode, name="reverse-geocode"),
    path("api/v1/app/version/", AppVersionView.as_view(), name="app-version"),
    path("api/v1/", include(api_patterns)),
    path("api/schema/", SpectacularAPIView.as_view(), name="schema"),
    path("api/docs/", SpectacularSwaggerView.as_view(url_name="schema"), name="swagger"),
]

# Media (restaurant photos, dish images) is served by Django itself so the
# Render deployment works without extra storage configuration.
if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
else:
    urlpatterns += [
        re_path(r"^media/(?P<path>.*)$", serve, {"document_root": settings.MEDIA_ROOT}),
    ]

# ---------------------------------------------------------------- website
urlpatterns += [
    path("", website.home, name="site-home"),
    path("features/", website.features, name="site-features"),
    path("download/", website.download, name="site-download"),
    path("download/file/", website.download_file, name="site-download-file"),
    path("support/", website.support, name="site-support"),
    path("privacy/", website.privacy, name="site-privacy"),
    path("terms/", website.terms, name="site-terms"),
]

# The compiled Flutter web app (served last so /api, /admin, /media and the
# marketing pages win). base-href is /app/ — see core/webapp.py.
urlpatterns += [
    path("app/", webapp.index, name="app"),
    path("app", webapp.index),
    re_path(r"^app/(?P<path>[\w./-]+)$", webapp.asset, name="app-asset"),
]

admin.site.site_header = "Zomato Clone Administration"
admin.site.site_title = "Zomato Clone Admin"
admin.site.index_title = "Platform management"
