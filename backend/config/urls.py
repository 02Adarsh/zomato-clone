from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path, re_path
from django.views.static import serve
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView

from core import webapp
from core.downloads import download as download_page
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

urlpatterns += [
    path("download/", download_page, name="download"),
    path("download", download_page),
]

# The compiled Flutter app (served last so /api, /admin and /media win).
urlpatterns += [
    path("", webapp.index, name="app"),
    re_path(r"^(?P<path>[\w./-]+)$", webapp.asset, name="app-asset"),
]

admin.site.site_header = "Zomato Clone Administration"
admin.site.site_title = "Zomato Clone Admin"
admin.site.index_title = "Platform management"
