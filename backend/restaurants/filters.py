import django_filters as filters
from django.db.models import Q

from .models import MenuItem, Restaurant


class RestaurantFilter(filters.FilterSet):
    q = filters.CharFilter(method="filter_search", label="Search name, cuisine, locality or dish")
    cuisine = filters.CharFilter(method="filter_cuisine", label="Comma separated cuisine slugs")
    veg = filters.BooleanFilter(method="filter_veg")
    min_rating = filters.NumberFilter(field_name="rating", lookup_expr="gte")
    max_price_for_two = filters.NumberFilter(field_name="price_for_two", lookup_expr="lte")
    locality = filters.CharFilter(field_name="locality", lookup_expr="icontains")
    city = filters.CharFilter(field_name="city", lookup_expr="iexact")
    open_now = filters.BooleanFilter(method="filter_open")
    has_offer = filters.BooleanFilter(method="filter_has_offer")
    photos = filters.BooleanFilter(method="filter_photos", label="Photo-verified kitchens")
    price_band = filters.CharFilter(method="filter_price_band", label="low | mid | high")
    sort = filters.CharFilter(method="filter_sort")

    class Meta:
        model = Restaurant
        fields = ["q", "cuisine", "veg", "min_rating", "max_price_for_two", "locality", "city", "open_now"]

    def filter_search(self, queryset, name, value):
        value = value.strip()
        if not value:
            return queryset
        return queryset.filter(
            Q(name__icontains=value)
            | Q(description__icontains=value)
            | Q(locality__icontains=value)
            | Q(cuisines__name__icontains=value)
            | Q(menu_items__name__icontains=value)
        ).distinct()

    def filter_cuisine(self, queryset, name, value):
        slugs = [s.strip() for s in value.split(",") if s.strip()]
        return queryset.filter(cuisines__slug__in=slugs).distinct() if slugs else queryset

    def filter_veg(self, queryset, name, value):
        if value is True:
            return queryset.filter(veg_type__in=["veg", "both"])
        return queryset.filter(veg_type__in=["non_veg", "both"])

    def filter_open(self, queryset, name, value):
        ids = [r.id for r in queryset if r.is_currently_open]
        return queryset.filter(id__in=ids) if value else queryset.exclude(id__in=ids)

    def filter_has_offer(self, queryset, name, value):
        from promotions.models import Coupon

        restaurant_ids = Coupon.objects.active().filter(
            Q(restaurant__isnull=True) | Q(restaurant__in=queryset)
        ).values_list("restaurant_id", flat=True)
        if value:
            return queryset.filter(Q(id__in=restaurant_ids) | Q(is_promoted=True)).distinct()
        return queryset

    def filter_photos(self, queryset, name, value):
        """Kitchens that uploaded real photos (Zomato's "photo verified")."""
        if value:
            return queryset.filter(gallery__isnull=False).distinct()
        return queryset

    def filter_price_band(self, queryset, name, value):
        bands = {
            "low": {"price_for_two__lt": 250},
            "mid": {"price_for_two__gte": 250, "price_for_two__lte": 400},
            "high": {"price_for_two__gt": 400},
        }
        lookup = bands.get((value or "").strip())
        return queryset.filter(**lookup) if lookup else queryset

    def filter_sort(self, queryset, name, value):
        mapping = {
            "rating": ("-rating", "-rating_count"),
            "delivery_time": ("avg_prep_minutes",),
            "price_low": ("price_for_two",),
            "price_high": ("-price_for_two",),
            "popular": ("-order_count", "-rating"),
            "newest": ("-created_at",),
        }
        return queryset.order_by(*mapping.get(value, ("-is_promoted", "-rating")))


class MenuItemFilter(filters.FilterSet):
    q = filters.CharFilter(field_name="name", lookup_expr="icontains")
    restaurant = filters.NumberFilter(field_name="restaurant_id")
    veg = filters.BooleanFilter(field_name="is_veg")
    available = filters.BooleanFilter(field_name="is_available")
    category = filters.NumberFilter(field_name="category_id")

    class Meta:
        model = MenuItem
        fields = ["q", "restaurant", "veg", "available", "category"]
