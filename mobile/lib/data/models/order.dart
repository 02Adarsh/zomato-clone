import 'json_utils.dart';

class OrderItemLine {
  const OrderItemLine({
    required this.name,
    this.variantName = '',
    this.quantity = 1,
    this.unitPrice = 0,
    this.total = 0,
    this.isVeg = true,
    this.image = '',
  });

  final String name;
  final String variantName;
  final int quantity;
  final double unitPrice;
  final double total;
  final bool isVeg;
  final String image;

  factory OrderItemLine.fromJson(Map<String, dynamic> json) => OrderItemLine(
        name: asString(json['name']),
        variantName: asString(json['variant_name']),
        quantity: asInt(json['quantity'], 1),
        unitPrice: asDouble(json['unit_price']),
        total: asDouble(json['total']),
        isVeg: asBool(json['is_veg'], true),
        image: asString(json['image']),
      );
}

class Rider {
  const Rider({
    this.name = '',
    this.phone = '',
    this.vehicle = '',
    this.rating = 0,
    this.latitude,
    this.longitude,
    this.updatedAt,
  });

  final String name;
  final String phone;
  final String vehicle;
  final double rating;
  final double? latitude;
  final double? longitude;

  /// When the rider's phone last sent a GPS ping.
  final DateTime? updatedAt;

  factory Rider.fromJson(Map<String, dynamic> json) => Rider(
        name: asString(json['name']),
        phone: asString(json['phone']),
        vehicle: asString(json['vehicle']),
        rating: asDouble(json['rating']),
        latitude: json['latitude'] == null ? null : asDouble(json['latitude']),
        longitude: json['longitude'] == null ? null : asDouble(json['longitude']),
        updatedAt: DateTime.tryParse(asString(json['updated_at']))?.toLocal(),
      );
}

class StatusLog {
  const StatusLog({required this.status, this.label = '', this.note = '', this.at = ''});

  final String status;
  final String label;
  final String note;
  final String at;

  factory StatusLog.fromJson(Map<String, dynamic> json) => StatusLog(
        status: asString(json['status']),
        label: asString(json['label']),
        note: asString(json['note']),
        at: asString(json['at'] ?? json['created_at']),
      );
}

class Order {
  const Order({
    required this.id,
    required this.orderNumber,
    required this.restaurantName,
    required this.status,
    required this.statusLabel,
    this.restaurantSlug = '',
    this.restaurantImage = '',
    this.paymentMethod = 'cod',
    this.paymentStatus = 'pending',
    this.subtotal = 0,
    this.deliveryFee = 0,
    this.packaging = 0,
    this.tax = 0,
    this.platformFee = 0,
    this.discount = 0,
    this.walletUsed = 0,
    this.tip = 0,
    this.total = 0,
    this.items = const [],
    this.itemsCount = 0,
    this.deliveryAddress = '',
    this.deliveryName = '',
    this.deliveryPhone = '',
    this.instructions = '',
    this.etaMinutes = 0,
    this.placedAt = '',
    this.deliveredAt,
    this.canCancel = false,
    this.isActive = false,
    this.rider,
    this.deliveryOtp = '',
    this.statusLogs = const [],
    this.cancelledReason = '',
  });

  final int id;
  final String orderNumber;
  final String restaurantName;
  final String restaurantSlug;
  final String restaurantImage;
  final String status;
  final String statusLabel;
  final String paymentMethod;
  final String paymentStatus;
  final double subtotal;
  final double deliveryFee;
  final double packaging;
  final double tax;
  final double platformFee;
  final double discount;
  final double walletUsed;
  final double tip;
  final double total;
  final List<OrderItemLine> items;
  final int itemsCount;
  final String deliveryAddress;
  final String deliveryName;
  final String deliveryPhone;
  final String instructions;
  final int etaMinutes;
  final String placedAt;
  final String? deliveredAt;
  final bool canCancel;
  final bool isActive;
  final Rider? rider;
  final String deliveryOtp;
  final List<StatusLog> statusLogs;
  final String cancelledReason;

  bool get isDelivered => status == 'delivered';
  bool get isCancelled => status == 'cancelled' || status == 'refunded';

  String get paymentLabel => switch (paymentMethod) {
        'cod' => 'Cash on delivery',
        'upi' => 'UPI',
        'card' => 'Card',
        'netbanking' => 'Net banking',
        'wallet' => 'Wallet',
        _ => paymentMethod.toUpperCase(),
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        id: asInt(json['id']),
        orderNumber: asString(json['order_number']),
        restaurantName: asString(json['restaurant_name']),
        restaurantSlug: asString(json['restaurant_slug']),
        restaurantImage: asString(json['restaurant_image']),
        status: asString(json['status'], 'placed'),
        statusLabel: asString(json['status_label']),
        paymentMethod: asString(json['payment_method'], 'cod'),
        paymentStatus: asString(json['payment_status'], 'pending'),
        subtotal: asDouble(json['subtotal']),
        deliveryFee: asDouble(json['delivery_fee']),
        packaging: asDouble(json['packaging_charge']),
        tax: asDouble(json['tax_amount']),
        platformFee: asDouble(json['platform_fee']),
        discount: asDouble(json['discount']),
        walletUsed: asDouble(json['wallet_used']),
        tip: asDouble(json['tip']),
        total: asDouble(json['total']),
        items: parseList(json['items'], OrderItemLine.fromJson),
        itemsCount: asInt(json['items_count']),
        deliveryAddress: asString(json['delivery_address']),
        deliveryName: asString(json['delivery_name']),
        deliveryPhone: asString(json['delivery_phone']),
        instructions: asString(json['instructions']),
        etaMinutes: asInt(json['eta_minutes']),
        placedAt: asString(json['placed_at']),
        deliveredAt: json['delivered_at'] as String?,
        canCancel: asBool(json['can_cancel']),
        isActive: asBool(json['is_active']),
        rider: json['rider'] is Map ? Rider.fromJson(asMap(json['rider'])) : null,
        deliveryOtp: asString(json['delivery_otp']),
        statusLogs: parseList(json['status_logs'], StatusLog.fromJson),
        cancelledReason: asString(json['cancelled_reason']),
      );
}

class OrderTracking {
  const OrderTracking({
    required this.orderNumber,
    required this.status,
    required this.statusLabel,
    this.progress = 0,
    this.etaMinutes = 0,
    this.isActive = false,
    this.timeline = const [],
    this.rider,
    this.deliveryAddress = '',
    this.otp = '',
    this.restaurantName = '',
    this.restaurantLatitude,
    this.restaurantLongitude,
    this.deliveryLatitude,
    this.deliveryLongitude,
    this.trackPoints = const [],
  });

  final String orderNumber;
  final String status;
  final String statusLabel;
  final int progress;
  final int etaMinutes;
  final bool isActive;
  final List<StatusLog> timeline;
  final Rider? rider;
  final String deliveryAddress;
  final String otp;
  final String restaurantName;
  final double? restaurantLatitude;
  final double? restaurantLongitude;
  final double? deliveryLatitude;
  final double? deliveryLongitude;

  /// GPS breadcrumbs the rider's phone posted (oldest → newest).
  final List<TrackPoint> trackPoints;

  static const List<Map<String, String>> steps = [
    {'key': 'placed', 'label': 'Order placed', 'icon': 'receipt'},
    {'key': 'accepted', 'label': 'Restaurant accepted', 'icon': 'check'},
    {'key': 'preparing', 'label': 'Preparing your food', 'icon': 'pan'},
    {'key': 'ready', 'label': 'Ready for pickup', 'icon': 'bag'},
    {'key': 'picked_up', 'label': 'Rider picked up', 'icon': 'bike'},
    {'key': 'out_for_delivery', 'label': 'Out for delivery', 'icon': 'bike'},
    {'key': 'delivered', 'label': 'Delivered', 'icon': 'home'},
  ];

  bool isStepDone(String key) {
    final done = timeline.map((e) => e.status).toList();
    if (done.contains(key)) return true;
    final currentIndex = steps.indexWhere((s) => s['key'] == status);
    final stepIndex = steps.indexWhere((s) => s['key'] == key);
    return currentIndex >= 0 && stepIndex >= 0 && stepIndex < currentIndex;
  }

  bool isStepCurrent(String key) => status == key;

  factory OrderTracking.fromJson(Map<String, dynamic> json) {
    final delivery = asMap(json['delivery']);
    final restaurant = asMap(json['restaurant']);
    return OrderTracking(
      orderNumber: asString(json['order_number']),
      status: asString(json['status']),
      statusLabel: asString(json['status_label']),
      progress: asInt(json['progress']),
      etaMinutes: asInt(json['eta_minutes']),
      isActive: asBool(json['is_active']),
      timeline: parseList(json['timeline'], StatusLog.fromJson),
      rider: json['rider'] is Map ? Rider.fromJson(asMap(json['rider'])) : null,
      deliveryAddress: asString(delivery['address']),
      otp: asString(delivery['otp']),
      restaurantName: asString(restaurant['name']),
      restaurantLatitude: restaurant['latitude'] == null ? null : asDouble(restaurant['latitude']),
      restaurantLongitude: restaurant['longitude'] == null ? null : asDouble(restaurant['longitude']),
      deliveryLatitude: delivery['latitude'] == null ? null : asDouble(delivery['latitude']),
      deliveryLongitude: delivery['longitude'] == null ? null : asDouble(delivery['longitude']),
      trackPoints: parseList(json['track_points'], TrackPoint.fromJson).reversed.toList(),
    );
  }
}


/// One GPS breadcrumb from the rider's phone.
class TrackPoint {
  const TrackPoint({required this.latitude, required this.longitude, this.at = ''});

  final double latitude;
  final double longitude;
  final String at;

  factory TrackPoint.fromJson(Map<String, dynamic> json) => TrackPoint(
        latitude: asDouble(json['latitude']),
        longitude: asDouble(json['longitude']),
        at: asString(json['at']),
      );
}
