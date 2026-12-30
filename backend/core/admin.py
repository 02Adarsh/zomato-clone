# Shared admin helpers live here; app-specific admins import `BaseAdmin`.
from django.contrib import admin


class BaseAdmin(admin.ModelAdmin):
    list_per_page = 25
    save_on_top = True


# ---------------------------------------------------------------------------
# Zomato-style admin dashboard: stat cards + quick actions on the index page.
# ---------------------------------------------------------------------------
from datetime import timedelta  # noqa: E402

from django.utils import timezone  # noqa: E402


def _zomato_stats():
    from accounts.models import User
    from orders.models import Order
    from promotions.models import Offer
    from restaurants.models import MenuItem, Restaurant

    today = timezone.now() - timedelta(hours=24)
    live = Order.objects.exclude(
        status__in=["delivered", "cancelled", "rejected"]
    ).count()
    return [
        {"label": "Restaurants", "value": Restaurant.objects.filter(is_active=True).count(),
         "hint": f"{Restaurant.objects.filter(is_open=True).count()} open right now"},
        {"label": "Dishes", "value": MenuItem.objects.count(),
         "hint": f"{MenuItem.objects.filter(is_available=False).count()} out of stock"},
        {"label": "Live orders", "value": live,
         "hint": f"{Order.objects.filter(created_at__gte=today).count()} in last 24h"},
        {"label": "Banners", "value": Offer.objects.filter(is_active=True).count(),
         "hint": "Home hero carousel"},
        {"label": "Customers", "value": User.objects.filter(role="customer").count(),
         "hint": "Registered accounts"},
        {"label": "Today's GMV", "value": "₹{:,.0f}".format(
            float(sum(o.total for o in Order.objects.filter(
                created_at__gte=today).exclude(status="cancelled")))),
         "hint": "Last 24 hours"},
    ]


def _patched_admin_index(request, extra_context=None):
    extra_context = {**(extra_context or {}), "zomato_stats": _zomato_stats()}
    return _original_index(request, extra_context)


_original_index = admin.site.index
admin.site.index = _patched_admin_index
admin.site.index_template = "admin/zomato_index.html"
admin.site.site_header = "Zomato Admin"
admin.site.site_title = "Zomato Admin"
admin.site.index_title = "Dashboard"
