import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../models/cart.dart';
import '../models/json_utils.dart';
import '../models/promo.dart';

class CartRepository {
  final ApiClient _api = ApiClient.instance;

  Future<Cart> getCart() async {
    final data = asMap(await _api.get('/cart/'));
    return Cart.fromJson(data);
  }

  Future<Cart> addItem({
    required int menuItemId,
    int quantity = 1,
    int? variantId,
    List<int> addonIds = const [],
    String notes = '',
    bool replace = false,
  }) async {
    final data = asMap(await _api.post('/cart/items/', data: {
      'menu_item': menuItemId,
      'quantity': quantity,
      if (variantId != null) 'variant': variantId,
      if (addonIds.isNotEmpty) 'addons': addonIds,
      if (notes.isNotEmpty) 'notes': notes,
      if (replace) 'replace': true,
    }));
    return Cart.fromJson(asMap(data['cart']));
  }

  Future<Cart> updateQuantity({required int lineId, required int quantity}) async {
    final data = asMap(await _api.patch('/cart/items/$lineId/', data: {'quantity': quantity}));
    return Cart.fromJson(data);
  }

  Future<Cart> removeItem(int lineId) async {
    final data = asMap(await _api.delete('/cart/items/$lineId/'));
    return Cart.fromJson(data);
  }

  Future<Cart> clear() async {
    final data = asMap(await _api.delete('/cart/'));
    return Cart.fromJson(data);
  }

  Future<Cart> applyCoupon(String code) async {
    final data = asMap(await _api.post('/cart/coupon/', data: {'code': code}));
    return Cart.fromJson(asMap(data['cart']));
  }

  Future<Cart> removeCoupon() async {
    final data = asMap(await _api.delete('/cart/coupon/'));
    return Cart.fromJson(data);
  }

  Future<Cart> updatePreferences({
    double? tip,
    String? instructions,
    bool? noCutlery,
    bool? contactless,
    String? scheduledFor,
  }) async {
    final data = asMap(await _api.patch('/cart/preferences/', data: {
      if (tip != null) 'tip': tip,
      if (instructions != null) 'instructions': instructions,
      if (noCutlery != null) 'no_cutlery': noCutlery,
      if (contactless != null) 'contactless': contactless,
      if (scheduledFor != null) 'scheduled_for': scheduledFor,
    }));
    return Cart.fromJson(data);
  }

  Future<Coupon> validateCoupon({required String code, required double subtotal, int? restaurantId}) async {
    final data = asMap(await _api.post('/coupons/validate/', data: {
      'code': code,
      'subtotal': subtotal,
      if (restaurantId != null) 'restaurant': restaurantId,
    }));
    return Coupon.fromJson(asMap(data['coupon']));
  }

  Future<List<Coupon>> availableCoupons({int? restaurantId}) async {
    final data = await _api.get('/coupons/available/', query: {
      if (restaurantId != null) 'restaurant': restaurantId,
    });
    if (data is List) return data.map((e) => Coupon.fromJson(asMap(e))).toList();
    return [];
  }

  Future<List<OfferBanner>> offers({String placement = 'home_hero'}) async {
    final data = await _api.get('/offers/', query: {'placement': placement});
    if (data is List) return data.map((e) => OfferBanner.fromJson(asMap(e))).toList();
    return [];
  }

  /// Helper used by the restaurant screen: add, or bump the quantity if the
  /// exact same item is already in the cart.
  Future<Cart> increment({required int menuItemId, int? variantId, List<int> addonIds = const []}) async {
    final cart = await getCart();
    CartLine? line;
    for (final candidate in cart.items) {
      if (candidate.menuItemId == menuItemId && candidate.variantId == variantId) {
        line = candidate;
        break;
      }
    }
    if (line != null && addonIds.isEmpty) {
      return updateQuantity(lineId: line.id, quantity: line.quantity + 1);
    }
    try {
      return await addItem(
        menuItemId: menuItemId,
        variantId: variantId,
        addonIds: addonIds,
      );
    } on ApiException catch (e) {
      if (e.isCartConflict) {
        throw const CartConflictException();
      }
      rethrow;
    }
  }
}

class CartConflictException implements Exception {
  const CartConflictException();
  String get message => 'Your cart has items from another restaurant.';
}
