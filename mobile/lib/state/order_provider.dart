import 'package:flutter/foundation.dart';

import '../core/api/api_exception.dart';
import '../data/models/order.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/restaurant_repository.dart';

class OrderProvider extends ChangeNotifier {
  OrderProvider(this._repo);

  final OrderRepository _repo;

  List<Order> active = [];
  List<Order> history = [];
  bool loading = false;
  String? error;
  OrderTracking? tracking;

  Future<void> loadAll() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([_repo.activeOrders(), _repo.history()]);
      active = results[0];
      history = results[1];
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<OrderTracking?> loadTracking(int orderId) async {
    try {
      tracking = await _repo.track(orderId);
      notifyListeners();
      return tracking;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<({Order order, Map<String, dynamic>? payment})?> placeOrder({
    required int addressId,
    required String paymentMethod,
    String? couponCode,
    double walletUsed = 0,
    double tip = 0,
    String instructions = '',
  }) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _repo.placeOrder(
        addressId: addressId,
        paymentMethod: paymentMethod,
        couponCode: couponCode,
        walletUsed: walletUsed,
        tip: tip,
        instructions: instructions,
      );
      await loadAll();
      return result;
    } on ApiException catch (e) {
      error = e.message;
      return null;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> confirmPaymentFor(int paymentId) async {
    await _repo.confirmPayment(paymentId);
  }

  Future<Order> orderDetail(int orderId) => _repo.detail(orderId);

  Future<void> submitReview({
    required int restaurantId,
    required int rating,
    String comment = '',
    int? orderId,
  }) async {
    await RestaurantRepository().postReview(
      restaurantId: restaurantId,
      rating: rating,
      comment: comment,
      orderId: orderId,
    );
  }

  Future<bool> cancel(int orderId, String reason) async {
    try {
      await _repo.cancel(orderId, reason);
      await loadAll();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteOrder(int orderId) async {
    try {
      await _repo.delete(orderId);
      history = history.where((o) => o.id != orderId).toList();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> reorder(int orderId) async {
    try {
      await _repo.reorder(orderId);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return false;
    }
  }
}
