import 'package:flutter/foundation.dart';

import '../core/api/api_exception.dart';
import '../data/models/catalog.dart';
import '../data/models/growth.dart';
import '../data/models/json_utils.dart';
import '../data/models/promo.dart';
import '../data/repositories/cart_repository.dart';
import '../data/repositories/restaurant_repository.dart';

/// Backs the home feed + explore tab.
class HomeProvider extends ChangeNotifier {
  HomeProvider(this._restaurants, this._cartRepo);

  final RestaurantRepository _restaurants;
  final CartRepository _cartRepo;

  bool loading = false;
  String? error;

  List<Restaurant> promoted = [];
  List<Restaurant> topRated = [];
  List<Restaurant> fastDelivery = [];
  List<Restaurant> pureVeg = [];
  List<Cuisine> cuisines = [];
  List<OfferBanner> banners = [];
  List<Coupon> coupons = [];

  // --- growth rails (all imagery served by the backend) -------------------
  List<DishCollection> mind = [];
  List<DishTile> budgetItems = [];
  String budgetTitle = 'Meals under ₹250';
  List<DishTile> healthyItems = [];
  List<MealPlan> mealPlans = [];
  List<DishTile> forYou = [];
  String forYouHeadline = 'Picked for you';
  String goldTeaser = '';
  double? goldPrice;
  List<Restaurant> dineoutVenues = [];
  String dineoutTitle = 'Book a table';

  // explore/filter state
  String? selectedCuisine;
  bool vegOnly = false;
  double? minRating;
  String sort = 'popular';
  /// Zomato's dish-price band filter: low / mid / high.
  String? priceBand;
  /// Photo-verified kitchens only (restaurants that uploaded real photos).
  bool photosOnly = false;
  /// Zomato "Host Mode" — bigger text for shared screens.
  bool hostMode = false;
  String searchQuery = '';
  List<Restaurant> results = [];
  List<DishSearchResult> dishResults = [];
  int resultCount = 0;

  double? _lat;
  double? _lng;
  bool _vegCache = false;

  Future<void> load({double? lat, double? lng, bool force = false}) async {
    if (loading) return;
    if (!force && promoted.isNotEmpty && _lat == lat && _lng == lng && _vegCache == vegOnly) return;
    _vegCache = vegOnly;
    _lat = lat;
    _lng = lng;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final feed = await _restaurants.homeFeed(lat: lat, lng: lng, vegOnly: vegOnly);
      promoted = _parse(feed['promoted']);
      topRated = _parse(feed['top_rated']);
      fastDelivery = _parse(feed['fast_delivery']);
      pureVeg = _parse(feed['pure_veg']);
      cuisines = feed['cuisines'] is List
          ? (feed['cuisines'] as List).map((e) => Cuisine.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : [];
      if (cuisines.isEmpty) cuisines = await _restaurants.cuisines(popularOnly: true);
      _parseGrowth(feed);
      banners = await _cartRepo.offers(placement: 'home_hero');
      if (banners.isEmpty && feed['banners'] is List) {
        banners = (feed['banners'] as List)
            .whereType<Map>()
            .map((e) => OfferBanner.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      coupons = await _cartRepo.availableCoupons();
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void _parseGrowth(Map<String, dynamic> feed) {
    mind = parseList(feed['whats_on_your_mind'], DishCollection.fromJson);
    final budget = feed['budget'];
    if (budget is Map) {
      budgetItems = parseList(budget['items'], DishTile.fromJson);
      budgetTitle = (budget['title'] ?? budgetTitle).toString();
    }
    final healthy = feed['healthy'];
    if (healthy is Map) {
      healthyItems = parseList(healthy['items'], DishTile.fromJson);
      mealPlans = parseList(healthy['meal_plans'], MealPlan.fromJson);
    }
    final gold = feed['gold'];
    if (gold is Map) {
      goldTeaser = (gold['teaser'] ?? '').toString();
      goldPrice = gold['price'] == null ? null : asDouble(gold['price']);
    }
    final dineout = feed['dineout'];
    if (dineout is Map) {
      dineoutVenues = parseList(dineout['venues'], Restaurant.fromJson);
      dineoutTitle = (dineout['title'] ?? dineoutTitle).toString();
    }
  }

  Future<void> loadForYou() async {
    try {
      final data = await _restaurants.forYou();
      forYou = data.items;
      forYouHeadline = data.headline;
      notifyListeners();
    } catch (_) {
      // Personalisation is a nice-to-have; never block the home feed on it.
    }
  }

  List<Restaurant> _parse(dynamic raw) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Restaurant.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> explore({bool resetPaging = true}) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (searchQuery.trim().length >= 2) {
        final res = await _restaurants.search(searchQuery);
        results = res.restaurants;
        dishResults = res.dishes;
        resultCount = res.restaurants.length;
      } else {
        dishResults = [];
        final res = await _restaurants.list(
          cuisine: selectedCuisine,
          vegOnly: vegOnly ? true : null,
          minRating: minRating,
          sort: priceBand == null ? sort : null,
          priceBand: priceBand,
          photosOnly: photosOnly,
          lat: _lat,
          lng: _lng,
        );
        results = res.restaurants;
        resultCount = res.count;
      }
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void setCuisine(String? slug) {
    selectedCuisine = selectedCuisine == slug ? null : slug;
    explore();
  }

  void setVegOnly(bool value) {
    vegOnly = value;
    explore();
  }

  void setPriceBand(String? band) {
    priceBand = priceBand == band ? null : band;
    explore();
  }

  void toggleHostMode() {
    hostMode = !hostMode;
    notifyListeners();
  }

  void setPhotosOnly(bool value) {
    photosOnly = value;
    explore();
  }

  void setMinRating(double? rating) {
    minRating = rating;
    explore();
  }

  void setSort(String value) {
    sort = value;
    explore();
  }

  void setQuery(String value) {
    searchQuery = value;
  }
}
