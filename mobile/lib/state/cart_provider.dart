import 'package:flutter/foundation.dart';

import '../core/api/api_exception.dart';
import '../data/models/cart.dart';
import '../data/repositories/cart_repository.dart';

class CartProvider extends ChangeNotifier {
  CartProvider(this._repo);

  final CartRepository _repo;

  Cart cart = const Cart();
  bool loading = false;
  bool mutating = false;
  String? error;

  int get count => cart.count;
  bool get isEmpty => cart.isEmpty;
  bool get hasItems => cart.items.isNotEmpty;
  double get total => cart.totals.total;
  double get subtotal => cart.totals.subtotal;
  String? get restaurantName => cart.restaurantName;

  Future<void> load({bool silent = false}) async {
    if (!silent) loading = true;
    notifyListeners();
    try {
      cart = await _repo.getCart();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } catch (e) {
      // Never let an unexpected parse/network error leave the screen blank.
      error = 'Could not load your cart. Check the backend and try again.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Returns false when the cart belongs to another restaurant (UI shows the
  /// "replace cart?" dialog and calls again with [replace] = true).
  Future<bool> addItem({
    required int menuItemId,
    int quantity = 1,
    int? variantId,
    List<int> addonIds = const [],
    String notes = '',
    bool replace = false,
  }) async {
    mutating = true;
    notifyListeners();
    try {
      cart = await _repo.addItem(
        menuItemId: menuItemId,
        quantity: quantity,
        variantId: variantId,
        addonIds: addonIds,
        notes: notes,
        replace: replace,
      );
      error = null;
      return true;
    } on ApiException catch (e) {
      if (e.isCartConflict) return false;
      error = e.message;
      return false;
    } finally {
      mutating = false;
      notifyListeners();
    }
  }

  Future<void> incrementLine(CartLine line) async {
    mutating = true;
    notifyListeners();
    try {
      cart = await _repo.updateQuantity(lineId: line.id, quantity: line.quantity + 1);
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      mutating = false;
      notifyListeners();
    }
  }

  Future<void> decrementLine(CartLine line) async {
    mutating = true;
    notifyListeners();
    try {
      cart = line.quantity <= 1
          ? await _repo.removeItem(line.id)
          : await _repo.updateQuantity(lineId: line.id, quantity: line.quantity - 1);
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      mutating = false;
      notifyListeners();
    }
  }

  Future<void> decrementByItem(int menuItemId) async {
    final line = cart.lineFor(menuItemId);
    if (line != null) await decrementLine(line);
  }

  Future<void> clear() async {
    mutating = true;
    notifyListeners();
    try {
      cart = await _repo.clear();
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      mutating = false;
      notifyListeners();
    }
  }

  Future<String?> applyCoupon(String code) async {
    mutating = true;
    notifyListeners();
    try {
      cart = await _repo.applyCoupon(code);
      error = null;
      return null;
    } on ApiException catch (e) {
      error = e.message;
      return e.message;
    } finally {
      mutating = false;
      notifyListeners();
    }
  }

  Future<void> removeCoupon() async {
    try {
      cart = await _repo.removeCoupon();
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> setTip(double tip) async {
    try {
      cart = await _repo.updatePreferences(tip: tip);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setEcoPreferences({bool? noCutlery, bool? contactless}) async {
    try {
      cart = await _repo.updatePreferences(
        noCutlery: noCutlery,
        contactless: contactless,
      );
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setInstructions(String text) async {
    try {
      cart = await _repo.updatePreferences(instructions: text);
    } catch (_) {}
    notifyListeners();
  }

  int quantityFor(int menuItemId) => cart.quantityFor(menuItemId);
}
