import 'json_utils.dart';

class CartLine {
  const CartLine({
    required this.id,
    required this.menuItemId,
    required this.name,
    this.image = '',
    this.isVeg = true,
    this.variantId,
    this.variantName = '',
    this.addonNames = const [],
    this.quantity = 1,
    this.unitPrice = 0,
    this.lineTotal = 0,
  });

  final int id;
  final int menuItemId;
  final String name;
  final String image;
  final bool isVeg;
  final int? variantId;
  final String variantName;
  final List<String> addonNames;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  factory CartLine.fromJson(Map<String, dynamic> json) {
    final addons = json['addon_details'];
    return CartLine(
      id: asInt(json['id']),
      menuItemId: asInt(json['menu_item']),
      name: asString(json['menu_item_name']),
      image: asString(json['image']),
      isVeg: asBool(json['is_veg'], true),
      variantId: json['variant'] == null ? null : asInt(json['variant']),
      variantName: asString(json['variant_name']),
      addonNames: addons is List
          ? addons.map((e) => asString(asMap(e)['name'])).where((e) => e.isNotEmpty).toList()
          : const [],
      quantity: asInt(json['quantity'], 1),
      unitPrice: asDouble(json['unit_price']),
      lineTotal: asDouble(json['line_total']),
    );
  }
}

class CartTotals {
  const CartTotals({
    this.itemCount = 0,
    this.subtotal = 0,
    this.deliveryFee = 0,
    this.packaging = 0,
    this.tax = 0,
    this.platformFee = 0,
    this.discount = 0,
    this.walletUsed = 0,
    this.tip = 0,
    this.total = 0,
    this.savings = 0,
    this.amountToFreeDelivery = 0,
    this.freeDeliveryThreshold = 499,
    this.rainFee = 0,
    this.isGold = false,
    this.goldPlan,
    this.memberSavings = 0,
    this.priorityDelivery = false,
  });

  final int itemCount;
  final double subtotal;
  final double deliveryFee;
  final double packaging;
  final double tax;
  final double platformFee;
  final double discount;
  final double walletUsed;
  final double tip;
  final double total;
  final double savings;
  final double amountToFreeDelivery;
  final double freeDeliveryThreshold;

  /// Weather surge (waived for Gold members) and membership flags.
  final double rainFee;
  final bool isGold;
  final String? goldPlan;
  final double memberSavings;
  final bool priorityDelivery;

  bool get hasDiscount => discount > 0;
  bool get qualifiesForFreeDelivery => amountToFreeDelivery <= 0;

  factory CartTotals.fromJson(Map<String, dynamic> json) => CartTotals(
        itemCount: asInt(json['item_count']),
        subtotal: asDouble(json['subtotal']),
        deliveryFee: asDouble(json['delivery_fee']),
        packaging: asDouble(json['packaging_charge']),
        tax: asDouble(json['tax_amount']),
        platformFee: asDouble(json['platform_fee']),
        rainFee: asDouble(json['rain_fee']),
        isGold: asBool(json['is_gold']),
        goldPlan: json['gold_plan'] as String?,
        memberSavings: asDouble(json['member_savings']),
        priorityDelivery: asBool(json['priority_delivery']),
        discount: asDouble(json['discount']),
        walletUsed: asDouble(json['wallet_used']),
        tip: asDouble(json['tip']),
        total: asDouble(json['total']),
        savings: asDouble(json['savings']),
        amountToFreeDelivery: asDouble(json['amount_to_free_delivery']),
        freeDeliveryThreshold: asDouble(json['free_delivery_threshold'], 499),
      );
}

class Cart {
  const Cart({
    this.id = 0,
    this.restaurantId,
    this.restaurantName,
    this.restaurantSlug,
    this.restaurantMinOrder = 0,
    this.restaurantIsOpen = true,
    this.couponCode,
    this.instructions = '',
    this.tip = 0,
    this.noCutlery = false,
    this.contactless = false,
    this.items = const [],
    this.totals = const CartTotals(),
  });

  final int id;
  final int? restaurantId;
  final String? restaurantName;
  final String? restaurantSlug;
  final double restaurantMinOrder;
  final bool restaurantIsOpen;
  final String? couponCode;
  final String instructions;
  final double tip;

  /// Plastic-free checkout preferences (Zomato's "no cutlery" toggle).
  final bool noCutlery;
  final bool contactless;
  final List<CartLine> items;
  final CartTotals totals;

  bool get isEmpty => items.isEmpty;
  bool get hasItems => items.isNotEmpty;
  int get count => items.fold(0, (sum, line) => sum + line.quantity);
  double get subtotal => totals.subtotal;

  int quantityFor(int menuItemId) =>
      items.where((l) => l.menuItemId == menuItemId).fold(0, (s, l) => s + l.quantity);

  CartLine? lineFor(int menuItemId) {
    for (final line in items) {
      if (line.menuItemId == menuItemId) return line;
    }
    return null;
  }

  factory Cart.fromJson(Map<String, dynamic> json) => Cart(
        id: asInt(json['id']),
        restaurantId: json['restaurant'] == null ? null : asInt(json['restaurant']),
        restaurantName: json['restaurant_name'] as String?,
        restaurantSlug: json['restaurant_slug'] as String?,
        restaurantMinOrder: asDouble(json['restaurant_min_order']),
        restaurantIsOpen: asBool(json['restaurant_is_open'], true),
        couponCode: json['coupon_code'] as String?,
        instructions: asString(json['instructions']),
        tip: asDouble(json['tip']),
        noCutlery: asBool(json['no_cutlery']),
        contactless: asBool(json['contactless']),
        items: parseList(json['items'], CartLine.fromJson),
        totals: json['totals'] is Map
            ? CartTotals.fromJson(asMap(json['totals']))
            : const CartTotals(),
      );
}
