import '../../core/api/api_client.dart';
import '../models/json_utils.dart';
import '../models/order.dart';

class OrderRepository {
  final ApiClient _api = ApiClient.instance;

  Future<({Order order, Map<String, dynamic>? payment})> placeOrder({
    required int addressId,
    required String paymentMethod,
    String? couponCode,
    double walletUsed = 0,
    double tip = 0,
    String instructions = '',
  }) async {
    final data = asMap(await _api.post('/orders/', data: {
      'address': addressId,
      'payment_method': paymentMethod,
      if (couponCode != null && couponCode.isNotEmpty) 'coupon_code': couponCode,
      'wallet_used': walletUsed,
      'tip': tip,
      if (instructions.isNotEmpty) 'instructions': instructions,
    }));
    return (
      order: Order.fromJson(asMap(data['order'])),
      payment: data['payment'] is Map ? asMap(data['payment']) : null,
    );
  }

  Future<List<Order>> orders({int page = 1, int pageSize = 20}) async {
    final data = asMap(await _api.get('/orders/', query: {'page': page, 'page_size': pageSize}));
    return parseList(data['results'], Order.fromJson);
  }

  Future<List<Order>> activeOrders() async {
    final data = await _api.get('/orders/active/');
    if (data is List) return data.map((e) => Order.fromJson(asMap(e))).toList();
    return [];
  }

  Future<List<Order>> history({int page = 1}) async {
    final data = asMap(await _api.get('/orders/history/', query: {'page': page}));
    return parseList(data['results'], Order.fromJson);
  }

  Future<Order> detail(int id) async {
    final data = asMap(await _api.get('/orders/$id/'));
    return Order.fromJson(data);
  }

  Future<OrderTracking> track(int id) async {
    final data = asMap(await _api.get('/orders/$id/track/'));
    return OrderTracking.fromJson(data);
  }

  Future<Order> cancel(int id, String reason) async {
    final data = asMap(await _api.post('/orders/$id/cancel/', data: {'reason': reason}));
    return Order.fromJson(data);
  }

  Future<void> delete(int id) async {
    await _api.delete('/orders/$id/');
  }

  Future<Order> reorder(int id) async {
    final data = asMap(await _api.post('/orders/$id/reorder/'));
    return Order.fromJson(asMap(data));
  }

  Future<Map<String, dynamic>> summary() async {
    return asMap(await _api.get('/orders/summary/'));
  }

  Future<Map<String, dynamic>> paymentMethods() async {
    final data = await _api.get('/payments/methods/');
    return {'methods': data};
  }

  Future<Map<String, dynamic>> confirmPayment(int paymentId) async {
    return asMap(await _api.post('/payments/$paymentId/confirm/', data: {'success': true}));
  }
}
