import 'json_utils.dart';

class Review {
  const Review({
    required this.id,
    required this.userName,
    required this.rating,
    this.comment = '',
    this.createdLabel = '',
    this.isVerified = false,
    this.helpfulCount = 0,
    this.ownerResponse = '',
    this.deliveryRating,
    this.avatarUrl,
  });

  final int id;
  final String userName;
  final int rating;
  final String comment;
  final String createdLabel;
  final bool isVerified;
  final int helpfulCount;
  final String ownerResponse;
  final int? deliveryRating;
  final String? avatarUrl;

  factory Review.fromJson(Map<String, dynamic> json) => Review(
        id: asInt(json['id']),
        userName: asString(json['user_name']),
        rating: asInt(json['rating']),
        comment: asString(json['comment']),
        createdLabel: asString(json['created_label']),
        isVerified: asBool(json['is_verified_order']),
        helpfulCount: asInt(json['helpful_count']),
        ownerResponse: asString(json['owner_response']),
        deliveryRating: json['delivery_rating'] == null ? null : asInt(json['delivery_rating']),
        avatarUrl: json['user_avatar'] as String?,
      );
}

class RatingSummary {
  const RatingSummary({
    this.average = 0,
    this.count = 0,
    this.histogram = const {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
  });

  final double average;
  final int count;
  final Map<int, int> histogram;

  factory RatingSummary.fromJson(Map<String, dynamic> json) {
    final raw = asMap(json['histogram']);
    return RatingSummary(
      average: asDouble(json['average']),
      count: asInt(json['count']),
      histogram: {
        for (var star = 5; star >= 1; star--) star: asInt(raw['$star']),
      },
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    this.body = '',
    this.type = 'system',
    this.isRead = false,
    this.createdAt = '',
    this.imageUrl = '',
    this.data = const {},
  });

  final int id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final String createdAt;
  final String imageUrl;
  final Map<String, dynamic> data;

  int? get orderId => data['order_id'] == null ? null : asInt(data['order_id']);

  String get emoji => switch (type) {
        'order' => '📦',
        'delivery' => '🛵',
        'payment' => '💳',
        'offer' => '🎁',
        'pickup' => '🏪',
        _ => '🔔',
      };

  DateTime? get when => DateTime.tryParse(createdAt)?.toLocal();

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: asInt(json['id']),
        title: asString(json['title']),
        body: asString(json['body']),
        type: asString(json['type'], 'system'),
        isRead: asBool(json['is_read']),
        createdAt: asString(json['created_at']),
        imageUrl: asString(json['image_url']),
        data: asMap(json['data']),
      );
}

class WalletTxn {
  const WalletTxn({
    this.id = '',
    this.title = '',
    this.subtitle = '',
    this.amount = '',
    this.direction = 'debit',
    this.kind = 'order',
    this.status = '',
    this.at = '',
  });

  final String id;
  final String title;
  final String subtitle;
  final String amount;
  final String direction;
  final String kind;
  final String status;
  final String at;

  bool get isCredit => direction == 'credit';

  double get value {
    final cleaned = amount.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  String get emoji => switch (kind) {
        'refund' => '↩️',
        'topup' => '➕',
        _ => '🍽️',
      };

  DateTime? get when => DateTime.tryParse(at)?.toLocal();

  factory WalletTxn.fromJson(Map<String, dynamic> json) => WalletTxn(
        id: asString(json['id']),
        title: asString(json['title']),
        subtitle: asString(json['subtitle']),
        amount: asString(json['amount']),
        direction: asString(json['direction'], 'debit'),
        kind: asString(json['kind'], 'order'),
        status: asString(json['status']),
        at: asString(json['at']),
      );
}

class WalletSummary {
  const WalletSummary({
    this.balance = 0,
    this.loyaltyPoints = 0,
    this.referralCode = '',
    this.totalOrders = 0,
    this.totalSpent = 0,
    this.transactions = const [],
  });

  final double balance;
  final int loyaltyPoints;
  final String referralCode;
  final int totalOrders;
  final double totalSpent;
  final List<WalletTxn> transactions;

  factory WalletSummary.fromJson(Map<String, dynamic> json) => WalletSummary(
        balance: asDouble(json['balance']),
        loyaltyPoints: asInt(json['loyalty_points']),
        referralCode: asString(json['referral_code']),
        totalOrders: asInt(json['total_orders']),
        totalSpent: asDouble(json['total_spent']),
        transactions: parseList(json['transactions'], WalletTxn.fromJson),
      );
}
