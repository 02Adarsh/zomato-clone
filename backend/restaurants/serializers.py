from rest_framework import serializers

from .models import AddOn, Cuisine, ItemVariant, MenuCategory, MenuItem, Restaurant, RestaurantImage


class CuisineSerializer(serializers.ModelSerializer):
    class Meta:
        model = Cuisine
        fields = ("id", "name", "slug", "emoji", "is_popular", "image")


class ItemVariantSerializer(serializers.ModelSerializer):
    class Meta:
        model = ItemVariant
        fields = ("id", "name", "price", "is_default")


class AddOnSerializer(serializers.ModelSerializer):
    class Meta:
        model = AddOn
        fields = ("id", "name", "price", "is_veg")


class MenuItemSerializer(serializers.ModelSerializer):
    variants = ItemVariantSerializer(many=True, read_only=True)
    addons = AddOnSerializer(many=True, read_only=True)
    discount_percent = serializers.ReadOnlyField()
    image = serializers.SerializerMethodField()
    category_name = serializers.CharField(source="category.name", read_only=True)

    class Meta:
        model = MenuItem
        fields = (
            "id", "restaurant", "category", "category_name", "name", "description",
            "image", "image_url", "price", "mrp", "discount_percent", "is_veg",
            "is_available", "is_bestseller", "is_recommended", "serves", "calories",
            "spice_level", "prep_minutes", "order_count", "position", "variants", "addons",
        )
        read_only_fields = ("order_count",)

    def get_image(self, obj):
        request = self.context.get("request")
        path = obj.display_image
        if not path:
            return None
        if path.startswith("http"):
            return path
        return request.build_absolute_uri(path) if request else path


class MenuCategorySerializer(serializers.ModelSerializer):
    items = serializers.SerializerMethodField()

    class Meta:
        model = MenuCategory
        fields = ("id", "name", "position", "is_active", "items")

    def get_items(self, obj):
        items = [i for i in obj.items.all() if i.is_available] if not self.context.get("include_unavailable") else list(obj.items.all())
        return MenuItemSerializer(items, many=True, context=self.context).data


class RestaurantListSerializer(serializers.ModelSerializer):
    cuisines = serializers.SerializerMethodField()
    image = serializers.SerializerMethodField()
    distance_km = serializers.SerializerMethodField()
    is_currently_open = serializers.ReadOnlyField()
    delivery_time_label = serializers.ReadOnlyField()
    offer_text = serializers.SerializerMethodField()
    is_favorite = serializers.SerializerMethodField()

    class Meta:
        model = Restaurant
        fields = (
            "id", "name", "slug", "cuisines", "image", "locality", "city", "veg_type",
            "rating", "rating_count", "price_for_two", "delivery_fee", "min_order",
            "delivery_time_label", "is_promoted", "is_currently_open", "distance_km",
            "offer_text", "is_favorite",
        )

    def get_cuisines(self, obj):
        return [c.name for c in obj.cuisines.all()]

    def get_image(self, obj):
        request = self.context.get("request")
        path = obj.image
        if not path:
            return None
        return request.build_absolute_uri(path) if request and not path.startswith("http") else path

    def get_distance_km(self, obj):
        lat = self.context.get("lat")
        lng = self.context.get("lng")
        if lat is None or lng is None:
            return None
        return obj.distance_from(lat, lng)

    def get_offer_text(self, obj):
        offers = self.context.get("offers") or {}
        return offers.get(obj.id)

    def get_is_favorite(self, obj):
        favorites = self.context.get("favorite_ids")
        return obj.id in favorites if favorites else False


class RestaurantDetailSerializer(RestaurantListSerializer):
    menu = serializers.SerializerMethodField()
    gallery = serializers.SerializerMethodField()
    timing_label = serializers.ReadOnlyField()
    total_ratings = serializers.IntegerField(source="rating_count", read_only=True)

    class Meta(RestaurantListSerializer.Meta):
        fields = RestaurantListSerializer.Meta.fields + (
            "description", "line1", "state", "pincode", "latitude", "longitude",
            "timing_label", "total_ratings", "accepts_online_payment", "packaging_charge",
            "menu", "gallery",
        )

    def get_menu(self, obj):
        categories = obj.menu_categories.filter(is_active=True).prefetch_related("items__variants", "items__addons")
        data = MenuCategorySerializer(categories, many=True, context=self.context).data
        # items that have no category still need to be orderable
        orphans = obj.menu_items.filter(category__isnull=True, is_available=True)
        if orphans.exists():
            data.append(
                {
                    "id": 0,
                    "name": "More items",
                    "position": 999,
                    "is_active": True,
                    "items": MenuItemSerializer(orphans, many=True, context=self.context).data,
                }
            )
        return data

    def get_gallery(self, obj):
        request = self.context.get("request")
        out = []
        for image in obj.gallery.all():
            url = image.image.url
            out.append(request.build_absolute_uri(url) if request else url)
        return out


class RestaurantWriteSerializer(serializers.ModelSerializer):
    cuisine_ids = serializers.PrimaryKeyRelatedField(
        many=True, queryset=Cuisine.objects.all(), source="cuisines", required=False
    )

    class Meta:
        model = Restaurant
        exclude = ("owner", "rating", "rating_count", "order_count", "slug")
        read_only_fields = ("created_at", "updated_at")


class RestaurantImageSerializer(serializers.ModelSerializer):
    class Meta:
        model = RestaurantImage
        fields = ("id", "restaurant", "image", "caption", "position")
