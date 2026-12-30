import '../../core/api/api_client.dart';
import '../models/catalog.dart';
import '../models/growth.dart';
import '../models/json_utils.dart';

/// Everything behind the Zomato-parity growth features.
class GrowthRepository {
  final ApiClient _api = ApiClient.instance;

  // ------------------------------------------------------------------- Gold
  Future<({List<GoldPlan> plans, Membership? membership})> goldPlans() async {
    final data = asMap(await _api.get('/membership/plans/'));
    return (
      plans: parseList(data['plans'], GoldPlan.fromJson),
      membership: data['membership'] == null
          ? null
          : Membership.fromJson(asMap(data['membership'])),
    );
  }

  Future<({Membership? membership, List<GoldPlan> plans, double totalSaved, int ordersSaved})>
      goldMe() async {
    final data = asMap(await _api.get('/membership/me/'));
    return (
      membership: data['membership'] == null
          ? null
          : Membership.fromJson(asMap(data['membership'])),
      plans: parseList(data['plans'], GoldPlan.fromJson),
      totalSaved: asDouble(data['total_saved']),
      ordersSaved: asInt(data['orders_saved']),
    );
  }

  Future<String> subscribeGold(String planCode, {String paymentMethod = 'wallet'}) async {
    final data = asMap(await _api.post('/membership/subscribe/', data: {
      'plan_code': planCode,
      'payment_method': paymentMethod,
    }));
    return asString(data['detail'], 'Welcome to Gold!');
  }

  Future<String> cancelGold() async {
    final data = asMap(await _api.post('/membership/cancel/', data: {}));
    return asString(data['detail'], 'Auto-renew turned off.');
  }

  // -------------------------------------------------------------- meal plans
  Future<({List<MealPlan> plans, List<dynamic> subscriptions})> mealPlans() async {
    final data = asMap(await _api.get('/meal-plans/'));
    return (
      plans: parseList(data['plans'], MealPlan.fromJson),
      subscriptions: data['subscriptions'] is List ? data['subscriptions'] as List : const [],
    );
  }

  Future<String> subscribeMealPlan(int id, {String preference = 'veg'}) async {
    final data = asMap(
        await _api.post('/meal-plans/$id/subscribe/', data: {'preference': preference}));
    return asString(data['detail'], 'Subscription started.');
  }

  // ---------------------------------------------------------------- dine out
  Future<({List<Restaurant> venues, List<String> slots})> diningVenues({String? query}) async {
    final data = asMap(await _api.get('/dining/venues/', query: {
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    }));
    return (
      venues: parseList(data['venues'], Restaurant.fromJson),
      slots: asStringList(data['slots_today']),
    );
  }

  Future<List<Map<String, dynamic>>> diningSlots(String slug, String date) async {
    final data = asMap(
        await _api.get('/dining/slots/', query: {'restaurant': slug, 'date': date}));
    if (data['slots'] is! List) return const [];
    return (data['slots'] as List).map((e) => asMap(e)).toList();
  }

  Future<({List<TableBooking> upcoming, List<TableBooking> past})> myBookings() async {
    final data = asMap(await _api.get('/dining/bookings/'));
    return (
      upcoming: parseList(data['upcoming'], TableBooking.fromJson),
      past: parseList(data['past'], TableBooking.fromJson),
    );
  }

  Future<TableBooking> bookTable({
    required int restaurantId,
    required String date,
    required String slot,
    int guests = 2,
    String occasion = 'casual',
    String notes = '',
  }) async {
    final data = asMap(await _api.post('/dining/bookings/', data: {
      'restaurant': restaurantId,
      'booking_date': date,
      'slot': slot,
      'guests': guests,
      'occasion': occasion,
      'notes': notes,
    }));
    return TableBooking.fromJson(asMap(data['booking']));
  }

  Future<void> cancelBooking(int id) => _api.post('/dining/bookings/$id/cancel/', data: {});

  // -------------------------------------------------------------- gift cards
  Future<({List<GiftCard> bought, List<GiftCard> redeemed, List<int> presets, double wallet})>
      giftCards() async {
    final data = asMap(await _api.get('/gift-cards/'));
    return (
      bought: parseList(data['bought'], GiftCard.fromJson),
      redeemed: parseList(data['redeemed'], GiftCard.fromJson),
      presets: (data['presets'] is List)
          ? (data['presets'] as List).map((e) => asInt(e)).toList()
          : const [100, 250, 500, 1000],
      wallet: asDouble(data['wallet_balance']),
    );
  }

  Future<String> buyGiftCard({
    required double amount,
    String recipientName = '',
    String recipientPhone = '',
    String message = '',
  }) async {
    final data = asMap(await _api.post('/gift-cards/', data: {
      'amount': amount,
      'recipient_name': recipientName,
      'recipient_phone': recipientPhone,
      'message': message,
    }));
    return asString(asMap(data['gift_card'])['code']);
  }

  Future<String> redeemGiftCard(String code) async {
    final data = asMap(await _api.post('/gift-cards/redeem/', data: {'code': code}));
    return asString(data['detail'], 'Gift card redeemed.');
  }

  // ---------------------------------------------------------------- referral
  Future<ReferralInfo> referral() async =>
      ReferralInfo.fromJson(asMap(await _api.get('/referral/me/')));

  Future<String> applyReferral(String code) async {
    final data = asMap(await _api.post('/referral/apply/', data: {'code': code}));
    return asString(data['detail'], 'Referral applied.');
  }

  // ----------------------------------------------------------------- support
  Future<({List<SupportTicket> tickets, List<String> quickActions, String agent})> tickets() async {
    final data = asMap(await _api.get('/support/tickets/'));
    return (
      tickets: parseList(data['tickets'], SupportTicket.fromJson),
      quickActions: asStringList(data['quick_actions']),
      agent: asString(data['agent'], 'Zomato Care'),
    );
  }

  Future<SupportTicket> createTicket(String subject, {String category = 'order', int? order}) async {
    final data = asMap(await _api.post('/support/tickets/', data: {
      'subject': subject,
      'category': category,
      if (order != null) 'order': order,
    }));
    return SupportTicket.fromJson(asMap(data['ticket']));
  }

  Future<SupportTicket> sendMessage(int ticketId, String body) async {
    final data = asMap(
        await _api.post('/support/tickets/$ticketId/', data: {'body': body}));
    return SupportTicket.fromJson(asMap(data['ticket']));
  }

  Future<void> resolveTicket(int id) =>
      _api.post('/support/tickets/$id/resolve/', data: {'resolution': 'Resolved by me'});

  // --------------------------------------------------------------- discovery
  Future<List<DishCollection>> mind() async {
    final data = asMap(await _api.get('/discovery/mind/'));
    return parseList(data['collections'], DishCollection.fromJson);
  }

  Future<({List<DishTile> items, List<MealPlan> plans})> healthy({int maxCalories = 550}) async {
    final data = asMap(await _api.get('/discovery/healthy/', query: {'max_calories': maxCalories}));
    return (
      items: parseList(data['items'], DishTile.fromJson),
      plans: parseList(data['meal_plans'], MealPlan.fromJson),
    );
  }

  Future<List<DishTile>> budget({double max = 250}) async {
    final data = asMap(await _api.get('/discovery/budget/', query: {'max': max}));
    return parseList(data['items'], DishTile.fromJson);
  }

  Future<({String headline, List<DishTile> items})> forYou() async {
    final data = asMap(await _api.get('/discovery/for-you/'));
    return (
      headline: asString(data['headline'], 'Picked for you'),
      items: parseList(data['items'], DishTile.fromJson),
    );
  }

  Future<({DishCollection? collection, List<DishTile> items})> collection(String slug) async {
    final data = asMap(await _api.get('/discovery/collections/$slug/'));
    return (
      collection: data['collection'] == null
          ? null
          : DishCollection.fromJson(asMap(data['collection'])),
      items: parseList(data['items'], DishTile.fromJson),
    );
  }
}
