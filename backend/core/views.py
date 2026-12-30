from django.db import connection
from django.utils import timezone
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response


@api_view(["GET"])
@permission_classes([AllowAny])
def health_check(request):
    """Liveness/readiness probe used by the Flutter app and load balancers."""
    db_ok = True
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            cursor.fetchone()
    except Exception:  # pragma: no cover
        db_ok = False
    return Response(
        {
            "status": "ok" if db_ok else "degraded",
            "database": "up" if db_ok else "down",
            "version": "1.0.0",
            "time": timezone.now().isoformat(),
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def reverse_geocode(request):
    """Nearest known locality for a GPS fix (used by "Current location").

    Zomato shows the street/area of the current pin; we resolve the nearest
    seeded restaurant locality so the header text actually changes.
    """
    from restaurants.models import Restaurant

    try:
        lat = float(request.query_params.get("lat"))
        lng = float(request.query_params.get("lng"))
    except (TypeError, ValueError):
        return Response({"detail": "lat and lng are required."}, status=400)

    best = None
    best_distance = 1e9
    for restaurant in Restaurant.objects.filter(is_active=True):
        distance = restaurant.distance_from(lat, lng)
        if distance is not None and distance < best_distance:
            best, best_distance = restaurant, distance

    if best is None:
        return Response({"label": "", "city": ""})

    parts = [part for part in (best.locality, best.city) if part]
    label = ", ".join(dict.fromkeys(parts))
    return Response({
        "label": label,
        "locality": best.locality,
        "city": best.city,
        "distance_km": round(best_distance, 2),
        "lat": lat,
        "lng": lng,
    })
