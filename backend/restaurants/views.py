from django.conf import settings
from django.db.models import Prefetch, Q
from django.utils import timezone
from django.shortcuts import get_object_or_404
from rest_framework import status, viewsets
from rest_framework.decorators import action, api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAuthenticatedOrReadOnly
from rest_framework.response import Response

from accounts.models import Favorite
from core.permissions import IsRestaurantOwner
from core.utils import haversine_km

from .filters import MenuItemFilter, RestaurantFilter
from .models import Cuisine, MenuCategory, MenuItem, Restaurant
from .serializers import (
    CuisineSerializer,
    MenuCategorySerializer,
    MenuItemSerializer,
    RestaurantDetailSerializer,
    RestaurantListSerializer,
    RestaurantWriteSerializer,
)


def _float(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


class CuisineViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Cuisine.objects.all()
    serializer_class = CuisineSerializer
    permission_classes = [AllowAny]
    pagination_class = None
    lookup_field = "slug"

    @action(detail=False, methods=["get"])
    def popular(self, request):
        qs = self.get_queryset().filter(is_popular=True)
        return Response(CuisineSerializer(qs, many=True, context={"request": request}).data)


class RestaurantViewSet(viewsets.ModelViewSet):
    """Public restaurant discovery + partner-side management.

    GET /restaurants/?q=biryani&cuisine=north-indian&min_rating=4&sort=rating&lat=..&lng=..
    """

    filterset_class = RestaurantFilter
    search_fields = ("name", "locality", "cuisines__name")
    ordering_fields = ("rating", "price_for_two", "avg_prep_minutes", "order_count")
    lookup_field = "slug"

    def get_queryset(self):
        qs = (
            Restaurant.objects.filter(is_active=True)
            .select_related("owner")
            .prefetch_related("cuisines", "gallery")
        )
        if self.action in {"list", "retrieve", "menu", "search"}:
            return qs
        # owners only see/manage their own restaurants
        user = self.request.user
        if user.is_authenticated and (user.is_staff or user.role == "admin"):
            return Restaurant.objects.all()
        if user.is_authenticated and user.role == "restaurant":
            return Restaurant.objects.filter(owner=user)
        return Restaurant.objects.none()

    def get_serializer_class(self):
        if self.action in {"create", "update", "partial_update"}:
            return RestaurantWriteSerializer
        if self.action == "retrieve":
            return RestaurantDetailSerializer
        return RestaurantListSerializer

    def get_permissions(self):
        if self.action in {"create", "update", "partial_update", "destroy", "toggle_open", "my_restaurant"}:
            return [IsRestaurantOwner()]
        return [AllowAny()]

    def get_serializer_context(self):
        ctx = super().get_serializer_context()
        lat = _float(self.request.query_params.get("lat"))
        lng = _float(self.request.query_params.get("lng"))
        ctx.update({"lat": lat, "lng": lng})
        user = self.request.user
        if user.is_authenticated:
            ctx["favorite_ids"] = set(
                Favorite.objects.filter(user=user).values_list("restaurant_id", flat=True)
            )
        return ctx

    def list(self, request, *args, **kwargs):
        queryset = self.filter_queryset(self.get_queryset())

        lat = _float(request.query_params.get("lat"))
        lng = _float(request.query_params.get("lng"))
        radius = _float(request.query_params.get("radius_km"))
        if lat is not None and lng is not None:
            in_range = [r for r in queryset if (r.distance_from(lat, lng) or 0) <= (radius or 9999)]
            if radius:
                queryset = queryset.filter(id__in=[r.id for r in in_range])

        page = self.paginate_queryset(queryset)
        objects = page if page is not None else queryset

        restaurant_ids = [r.id for r in objects]
        from promotions.models import Coupon

        offers = {}
        for coupon in Coupon.objects.active().filter(
            Q(restaurant__isnull=True) | Q(restaurant_id__in=restaurant_ids)
        ):
            for rid in (restaurant_ids if coupon.restaurant_id is None else [coupon.restaurant_id]):
                if rid not in offers or coupon.value > 0:
                    offers[rid] = coupon.headline

        serializer = self.get_serializer(
            objects, many=True, context={**self.get_serializer_context(), "offers": offers}
        )
        if page is not None:
            return self.get_paginated_response(serializer.data)
        return Response(serializer.data)

    def retrieve(self, request, *args, **kwargs):
        restaurant = self.get_object()
        serializer = self.get_serializer(restaurant)
        return Response(serializer.data)

    @action(detail=True, methods=["get"], permission_classes=[AllowAny])
    def menu(self, request, slug=None):
        restaurant = self.get_object()
        categories = restaurant.menu_categories.filter(is_active=True).prefetch_related(
            "items__variants", "items__addons"
        )
        return Response(
            {
                "restaurant": {
                    "id": restaurant.id,
                    "name": restaurant.name,
                    "slug": restaurant.slug,
                    "is_open": restaurant.is_currently_open,
                },
                "categories": MenuCategorySerializer(
                    categories, many=True, context=self.get_serializer_context()
                ).data,
            }
        )

    @action(detail=True, methods=["post"], permission_classes=[IsAuthenticatedOrReadOnly])
    def toggle_favorite(self, request, slug=None):
        restaurant = self.get_object()
        if not request.user.is_authenticated:
            return Response({"detail": "Login required."}, status=status.HTTP_401_UNAUTHORIZED)
        favorite = Favorite.objects.filter(user=request.user, restaurant=restaurant).first()
        if favorite:
            favorite.delete()
            return Response({"favorited": False})
        Favorite.objects.create(user=request.user, restaurant=restaurant)
        return Response({"favorited": True}, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["patch"], permission_classes=[IsRestaurantOwner])
    def toggle_open(self, request, slug=None):
        restaurant = self.get_object()
        restaurant.is_open = not restaurant.is_open
        restaurant.save(update_fields=["is_open"])
        return Response({"is_open": restaurant.is_open})

    @action(detail=False, methods=["get"], permission_classes=[IsRestaurantOwner])
    def my_restaurant(self, request):
        restaurant = self.get_queryset().first()
        if not restaurant:
            return Response({"detail": "No restaurant linked to this account."},
                            status=status.HTTP_404_NOT_FOUND)
        return Response(RestaurantDetailSerializer(restaurant, context={"request": request}).data)


@api_view(["GET"])
@permission_classes([AllowAny])
def search(request):
    """Unified search across restaurants and dishes (Zomato search bar)."""
    query = (request.query_params.get("q") or "").strip()
    if len(query) < 2:
        return Response({"restaurants": [], "dishes": [], "query": query})

    restaurants = Restaurant.objects.filter(is_active=True).filter(
        Q(name__icontains=query) | Q(cuisines__name__icontains=query) | Q(locality__icontains=query)
    ).distinct()[:10]
    dishes = MenuItem.objects.filter(is_available=True, name__icontains=query).select_related(
        "restaurant"
    )[:15]

    return Response(
        {
            "query": query,
            "restaurants": RestaurantListSerializer(
                restaurants, many=True, context={"request": request}
            ).data,
            "dishes": [
                {
                    "id": d.id,
                    "name": d.name,
                    "price": str(d.price),
                    "image": d.display_image,
                    "is_veg": d.is_veg,
                    "restaurant_id": d.restaurant_id,
                    "restaurant_name": d.restaurant.name,
                    "restaurant_slug": d.restaurant.slug,
                }
                for d in dishes
            ],
        }
    )


@api_view(["GET"])
@permission_classes([AllowAny])
def nearby(request):
    """Home feed: promoted carousels, top-rated nearby, quick cuisines."""
    lat = _float(request.query_params.get("lat"))
    lng = _float(request.query_params.get("lng"))
    qs = Restaurant.objects.filter(is_active=True).prefetch_related("cuisines")
    # VEG MODE — pure-veg kitchens only when the toggle is on.
    veg_only = str(request.query_params.get("veg", "")).lower() in ("1", "true", "yes")
    if veg_only:
        # Veg mode keeps pure-veg kitchens plus mixed kitchens that serve veg.
        qs = qs.filter(veg_type__in=["veg", "both"])

    def payload(queryset):
        from promotions.models import Coupon

        items = list(queryset)
        if lat is not None and lng is not None:
            items.sort(key=lambda r: r.distance_from(lat, lng) or 999)
        items = items[:12]
        # Deal chips ("₹105 OFF above ₹349") on every home card, like Zomato.
        ids = [r.id for r in items]
        offers = {}
        # Global coupons first, then the restaurant's own deal wins.
        coupons = sorted(
            Coupon.objects.active().filter(Q(restaurant__isnull=True) | Q(restaurant_id__in=ids)),
            key=lambda c: 0 if c.restaurant_id is None else 1,
        )
        for coupon in coupons:
            for rid in (ids if coupon.restaurant_id is None else [coupon.restaurant_id]):
                if coupon.restaurant_id is not None or rid not in offers:
                    offers[rid] = coupon.headline
        return RestaurantListSerializer(
            items,
            many=True,
            context={"request": request, "lat": lat, "lng": lng, "offers": offers},
        ).data

    # Growth rails are imported lazily so the catalogue app stays dependency-free.
    from growth.models import DishCollection, MealPlan, MembershipPlan, TableBooking
    from growth.serializers import DishCollectionSerializer, MealPlanSerializer
    from promotions.models import Offer
    from promotions.serializers import OfferSerializer

    from .serializers import MenuItemSerializer

    def dish_rail(queryset, limit=10):
        if not queryset:
            return []
        return MenuItemSerializer(
            list(queryset)[:limit], many=True, context={"request": request}
        ).data

    budget_cap = settings.BUDGET_MEAL_CAP
    drink_categories = ("Shakes", "Beverages", "Sides & Drinks", "Desserts",
                        "Cakes & Brownies", "Indian Sweets")
    budget_items = (
        MenuItem.objects.filter(is_available=True, price__lte=budget_cap,
                                restaurant__is_active=True)
        .exclude(category__name__in=drink_categories)
        .select_related("restaurant").order_by("-order_count", "price")[:12]
    )
    healthy_items = (
        MenuItem.objects.filter(is_available=True, calories__lte=settings.HEALTHY_CALORIE_LIMIT,
                                calories__isnull=False, restaurant__is_active=True)
        .select_related("restaurant").order_by("calories")[:12]
    )

    mind = DishCollection.objects.filter(is_active=True, kind=DishCollection.Kind.MIND)
    trending = DishCollection.objects.filter(is_active=True,
                                             kind=DishCollection.Kind.TRENDING).first()
    gold_plan = MembershipPlan.objects.filter(
        is_active=True, tier=MembershipPlan.Tier.GOLD
    ).order_by("price").first()

    return Response(
        {
            "promoted": payload(qs.filter(is_promoted=True)[:12]),
            "top_rated": payload(qs.filter(rating__gte=4)[:12]),
            "fast_delivery": payload(qs.order_by("avg_prep_minutes")[:12]),
            "pure_veg": payload(qs.filter(veg_type="veg")[:12]),
            "cuisines": CuisineSerializer(
                Cuisine.objects.filter(is_popular=True)[:12], many=True, context={"request": request}
            ).data,
            # --- backend-driven imagery -------------------------------------
            "banners": OfferSerializer(
                Offer.objects.filter(is_active=True, placement=Offer.Placement.HOME_HERO)
                .order_by("position")[:6],
                many=True, context={"request": request},
            ).data,
            "whats_on_your_mind": DishCollectionSerializer(
                mind, many=True, context={"request": request}
            ).data,
            "trending": (
                DishCollectionSerializer(trending, context={"request": request}).data
                if trending else None
            ),
            # --- Zomato-style discovery rails -------------------------------
            "budget": {
                "title": "Meals under ₹{}".format(int(budget_cap)),
                "max_price": str(budget_cap),
                "items": dish_rail(budget_items),
            },
            "healthy": {
                "title": "Healthy picks",
                "max_calories": settings.HEALTHY_CALORIE_LIMIT,
                "items": dish_rail(healthy_items),
                "meal_plans": MealPlanSerializer(
                    MealPlan.objects.filter(is_active=True)[:3], many=True,
                    context={"request": request},
                ).data,
            },
            "gold": {
                "teaser": "Free delivery above ₹99 with Gold",
                "price": str(gold_plan.price) if gold_plan else None,
                "days": gold_plan.duration_days if gold_plan else None,
                "plan_code": gold_plan.code if gold_plan else None,
            },
            "dineout": {
                "title": "Book a table, save up to 40%",
                "venues": RestaurantListSerializer(
                    qs.filter(accepts_bookings=True)[:8], many=True,
                    context={"request": request},
                ).data,
                "slots_today": TableBooking.slots_for(timezone.localdate())[:6],
            },
            "quick_filters": [
                {"key": "rating4", "label": "Rating 4.0+", "icon": "star"},
                {"key": "under30", "label": "Under 30 mins", "icon": "schedule"},
                {"key": "budget", "label": "Under ₹250", "icon": "currency_rupee"},
                {"key": "veg", "label": "Pure veg", "icon": "eco"},
                {"key": "gold", "label": "Gold partners", "icon": "workspace_premium"},
            ],
        }
    )


class MenuItemViewSet(viewsets.ModelViewSet):
    """Menu CRUD for restaurant partners; read-only browsing for customers."""

    serializer_class = MenuItemSerializer
    filterset_class = MenuItemFilter
    search_fields = ("name", "description")
    pagination_class = None

    def get_queryset(self):
        qs = MenuItem.objects.select_related("restaurant", "category").prefetch_related(
            "variants", "addons"
        )
        user = self.request.user
        if self.request.method in ("GET", "HEAD", "OPTIONS"):
            return qs.filter(is_available=True, restaurant__is_active=True)
        if user.is_authenticated and (user.is_staff or user.role == "admin"):
            return qs
        if user.is_authenticated and user.role == "restaurant":
            return qs.filter(restaurant__owner=user)
        return qs.none()

    def get_permissions(self):
        if self.request.method in ("GET", "HEAD", "OPTIONS"):
            return [AllowAny()]
        return [IsRestaurantOwner()]

    def perform_create(self, serializer):
        restaurant = serializer.validated_data["restaurant"]
        if not (self.request.user.is_staff or restaurant.owner == self.request.user):
            from rest_framework.exceptions import PermissionDenied

            raise PermissionDenied("You can only add items to your own restaurant.")
        serializer.save()

    @action(detail=True, methods=["patch"], permission_classes=[IsRestaurantOwner])
    def availability(self, request, pk=None):
        item = self.get_object()
        item.is_available = bool(request.data.get("is_available", not item.is_available))
        item.save(update_fields=["is_available"])
        return Response({"id": item.id, "is_available": item.is_available})


class MenuCategoryViewSet(viewsets.ModelViewSet):
    serializer_class = MenuCategorySerializer
    permission_classes = [IsRestaurantOwner]
    pagination_class = None
    filterset_fields = ["restaurant"]

    def get_queryset(self):
        user = self.request.user
        qs = MenuCategory.objects.prefetch_related("items__variants", "items__addons")
        if user.is_staff or user.role == "admin":
            return qs
        return qs.filter(restaurant__owner=user)
