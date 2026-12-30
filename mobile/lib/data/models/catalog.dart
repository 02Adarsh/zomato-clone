import 'json_utils.dart';

class Cuisine {
  const Cuisine({
    required this.id,
    required this.name,
    this.slug = '',
    this.emoji = '🍽️',
    this.image = '',
    this.imageCredit = '',
  });

  final int id;
  final String name;
  final String slug;
  final String emoji;

  /// Real photo served by the backend media pipeline (never hard-coded).
  final String image;
  final String imageCredit;

  factory Cuisine.fromJson(Map<String, dynamic> json) => Cuisine(
        id: asInt(json['id']),
        name: asString(json['name']),
        slug: asString(json['slug']),
        emoji: asString(json['emoji'], '🍽️'),
        image: asString(json['image']),
        imageCredit: asString(json['image_credit']),
      );
}

class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    required this.slug,
    this.cuisines = const [],
    this.image = '',
    this.locality = '',
    this.city = '',
    this.vegType = 'both',
    this.rating = 0,
    this.ratingCount = 0,
    this.priceForTwo = 0,
    this.deliveryFee = 0,
    this.minOrder = 0,
    this.deliveryTimeLabel = '',
    this.isPromoted = false,
    this.isOpen = true,
    this.distanceKm,
    this.offerText,
    this.isFavorite = false,
    this.description = '',
    this.timingLabel = '',
    this.packagingCharge = 0,
    this.menu = const [],
    this.gallery = const [],
    this.latitude,
    this.longitude,
  });

  final int id;
  final String name;
  final String slug;
  final List<String> cuisines;
  final String image;
  final String locality;
  final String city;
  final String vegType;
  final double rating;
  final int ratingCount;
  final double priceForTwo;
  final double deliveryFee;
  final double minOrder;
  final String deliveryTimeLabel;
  final bool isPromoted;
  final bool isOpen;
  final double? distanceKm;
  final String? offerText;
  final bool isFavorite;
  final String description;
  final String timingLabel;
  final double packagingCharge;
  final List<MenuCategory> menu;
  final List<String> gallery;
  final double? latitude;
  final double? longitude;

  String get cuisineLabel => cuisines.join(', ');
  bool get isVegOnly => vegType == 'veg';

  factory Restaurant.fromJson(Map<String, dynamic> json) => Restaurant(
        id: asInt(json['id']),
        name: asString(json['name']),
        slug: asString(json['slug']),
        cuisines: asStringList(json['cuisines']),
        image: asString(json['image']),
        locality: asString(json['locality']),
        city: asString(json['city']),
        vegType: asString(json['veg_type'], 'both'),
        rating: asDouble(json['rating']),
        ratingCount: asInt(json['rating_count']),
        priceForTwo: asDouble(json['price_for_two']),
        deliveryFee: asDouble(json['delivery_fee']),
        minOrder: asDouble(json['min_order']),
        deliveryTimeLabel: asString(json['delivery_time_label']),
        isPromoted: asBool(json['is_promoted']),
        isOpen: asBool(json['is_currently_open'], true),
        distanceKm: json['distance_km'] == null ? null : asDouble(json['distance_km']),
        offerText: json['offer_text'] as String?,
        isFavorite: asBool(json['is_favorite']),
        description: asString(json['description']),
        timingLabel: asString(json['timing_label']),
        packagingCharge: asDouble(json['packaging_charge']),
        menu: parseList(json['menu'], MenuCategory.fromJson),
        gallery: asStringList(json['gallery']),
        latitude: json['latitude'] == null ? null : asDouble(json['latitude']),
        longitude: json['longitude'] == null ? null : asDouble(json['longitude']),
      );

  Restaurant copyWith({bool? isFavorite}) => Restaurant(
        id: id,
        name: name,
        slug: slug,
        cuisines: cuisines,
        image: image,
        locality: locality,
        city: city,
        vegType: vegType,
        rating: rating,
        ratingCount: ratingCount,
        priceForTwo: priceForTwo,
        deliveryFee: deliveryFee,
        minOrder: minOrder,
        deliveryTimeLabel: deliveryTimeLabel,
        isPromoted: isPromoted,
        isOpen: isOpen,
        distanceKm: distanceKm,
        offerText: offerText,
        isFavorite: isFavorite ?? this.isFavorite,
        description: description,
        timingLabel: timingLabel,
        packagingCharge: packagingCharge,
        menu: menu,
        gallery: gallery,
        latitude: latitude,
        longitude: longitude,
      );
}

class MenuCategory {
  const MenuCategory({required this.id, required this.name, this.items = const []});

  final int id;
  final String name;
  final List<MenuItem> items;

  factory MenuCategory.fromJson(Map<String, dynamic> json) => MenuCategory(
        id: asInt(json['id']),
        name: asString(json['name']),
        items: parseList(json['items'], MenuItem.fromJson),
      );
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    this.description = '',
    this.image = '',
    this.price = 0,
    this.mrp,
    this.discountPercent = 0,
    this.isVeg = true,
    this.isAvailable = true,
    this.isBestseller = false,
    this.isRecommended = false,
    this.serves = '',
    this.calories,
    this.spiceLevel = 1,
    this.variants = const [],
    this.addons = const [],
    this.restaurantId = 0,
  });

  final int id;
  final String name;
  final String description;
  final String image;
  final double price;
  final double? mrp;
  final int discountPercent;
  final bool isVeg;
  final bool isAvailable;
  final bool isBestseller;
  final bool isRecommended;
  final String serves;
  final int? calories;
  final int spiceLevel;
  final List<ItemVariant> variants;
  final List<AddOn> addons;
  final int restaurantId;

  bool get hasCustomisation => variants.isNotEmpty || addons.isNotEmpty;

  factory MenuItem.fromJson(Map<String, dynamic> json) => MenuItem(
        id: asInt(json['id']),
        name: asString(json['name']),
        description: asString(json['description']),
        image: asString(json['image']),
        price: asDouble(json['price']),
        mrp: json['mrp'] == null ? null : asDouble(json['mrp']),
        discountPercent: asInt(json['discount_percent']),
        isVeg: asBool(json['is_veg'], true),
        isAvailable: asBool(json['is_available'], true),
        isBestseller: asBool(json['is_bestseller']),
        isRecommended: asBool(json['is_recommended']),
        serves: asString(json['serves']),
        calories: json['calories'] == null ? null : asInt(json['calories']),
        spiceLevel: asInt(json['spice_level'], 1),
        variants: parseList(json['variants'], ItemVariant.fromJson),
        addons: parseList(json['addons'], AddOn.fromJson),
        restaurantId: asInt(json['restaurant']),
      );
}

class ItemVariant {
  const ItemVariant({required this.id, required this.name, required this.price, this.isDefault = false});

  final int id;
  final String name;
  final double price;
  final bool isDefault;

  factory ItemVariant.fromJson(Map<String, dynamic> json) => ItemVariant(
        id: asInt(json['id']),
        name: asString(json['name']),
        price: asDouble(json['price']),
        isDefault: asBool(json['is_default']),
      );
}

class AddOn {
  const AddOn({required this.id, required this.name, required this.price, this.isVeg = true});

  final int id;
  final String name;
  final double price;
  final bool isVeg;

  factory AddOn.fromJson(Map<String, dynamic> json) => AddOn(
        id: asInt(json['id']),
        name: asString(json['name']),
        price: asDouble(json['price']),
        isVeg: asBool(json['is_veg'], true),
      );
}

class DishSearchResult {
  const DishSearchResult({
    required this.id,
    required this.name,
    required this.price,
    required this.restaurantName,
    required this.restaurantSlug,
    this.image = '',
    this.isVeg = true,
  });

  final int id;
  final String name;
  final double price;
  final String restaurantName;
  final String restaurantSlug;
  final String image;
  final bool isVeg;

  factory DishSearchResult.fromJson(Map<String, dynamic> json) => DishSearchResult(
        id: asInt(json['id']),
        name: asString(json['name']),
        price: asDouble(json['price']),
        restaurantName: asString(json['restaurant_name']),
        restaurantSlug: asString(json['restaurant_slug']),
        image: asString(json['image']),
        isVeg: asBool(json['is_veg'], true),
      );
}
