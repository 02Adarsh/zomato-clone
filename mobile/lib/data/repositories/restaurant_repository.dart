import '../models/catalog.dart';
import '../models/growth.dart';
import '../models/json_utils.dart';
import '../models/social.dart';
import '../../core/api/api_client.dart';

class RestaurantRepository {
  final ApiClient _api = ApiClient.instance;

  /// Personalised dish rail ("for you") built from order history + the clock.
  Future<({String headline, List<DishTile> items})> forYou() async {
    final data = asMap(await _api.get('/discovery/for-you/'));
    return (
      headline: asString(data['headline'], 'Picked for you'),
      items: parseList(data['items'], DishTile.fromJson),
    );
  }

  Future<Map<String, dynamic>> homeFeed({double? lat, double? lng, bool vegOnly = false}) async {
    final data = asMap(await _api.get('/home/', query: {
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (vegOnly) 'veg': 1,
    }));
    return data;
  }

  Future<({List<Restaurant> restaurants, int count})> list({
    String? query,
    String? cuisine,
    bool? vegOnly,
    double? minRating,
    String? sort,
    String? priceBand,
    bool photosOnly = false,
    bool openNow = false,
    double? lat,
    double? lng,
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = asMap(await _api.get('/restaurants/', query: {
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (cuisine != null && cuisine.isNotEmpty) 'cuisine': cuisine,
      if (vegOnly == true) 'veg': true,
      if (minRating != null) 'min_rating': minRating,
      if (sort != null) 'sort': sort,
      if (priceBand != null) 'price_band': priceBand,
      if (photosOnly) 'photos': true,
      if (openNow) 'open_now': true,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      'page': page,
      'page_size': pageSize,
    }));
    return (
      restaurants: parseList(data['results'], Restaurant.fromJson),
      count: asInt(data['count']),
    );
  }

  Future<Restaurant> detail(String slug, {double? lat, double? lng}) async {
    final data = asMap(await _api.get('/restaurants/$slug/', query: {
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    }));
    return Restaurant.fromJson(data);
  }

  Future<({List<Restaurant> restaurants, List<DishSearchResult> dishes})> search(String query) async {
    final data = asMap(await _api.get('/search/', query: {'q': query}));
    return (
      restaurants: parseList(data['restaurants'], Restaurant.fromJson),
      dishes: parseList(data['dishes'], DishSearchResult.fromJson),
    );
  }

  Future<List<Cuisine>> cuisines({bool popularOnly = false}) async {
    final data = await _api.get(popularOnly ? '/cuisines/popular/' : '/cuisines/');
    if (data is List) return data.map((e) => Cuisine.fromJson(asMap(e))).toList();
    return [];
  }

  Future<bool> toggleFavorite(String slug) async {
    final data = asMap(await _api.post('/restaurants/$slug/toggle_favorite/'));
    return asBool(data['favorited']);
  }

  Future<List<Restaurant>> favorites() async {
    final data = asMap(await _api.get('/favorites/'));
    final list = data['results'] is List ? data['results'] : data;
    final out = <Restaurant>[];
    if (list is List) {
      for (final item in list) {
        final map = asMap(item);
        final nested = map['restaurant'];
        if (nested != null) {
          out.add(Restaurant(
            id: asInt(map['restaurant']),
            name: asString(map['restaurant_name']),
            slug: asString(map['restaurant_slug']),
            image: asString(map['restaurant_image']),
            rating: asDouble(map['restaurant_rating']),
            isFavorite: true,
            cuisines: const [],
          ));
        }
      }
    }
    return out;
  }

  Future<List<Review>> reviews(int restaurantId) async {
    final listData = asMap(await _api.get('/reviews/', query: {
      'restaurant': restaurantId,
      'page_size': 20,
    }));
    return parseList(listData['results'], Review.fromJson);
  }

  Future<RatingSummary> ratingSummary(int restaurantId) async {
    final data = asMap(await _api.get('/reviews/summary/', query: {'restaurant': restaurantId}));
    return RatingSummary.fromJson(data);
  }

  Future<void> postReview({
    required int restaurantId,
    required int rating,
    String comment = '',
    int? orderId,
    int? deliveryRating,
  }) async {
    await _api.post('/reviews/', data: {
      'restaurant': restaurantId,
      'rating': rating,
      'comment': comment,
      if (orderId != null) 'order': orderId,
      if (deliveryRating != null) 'delivery_rating': deliveryRating,
    });
  }
}
