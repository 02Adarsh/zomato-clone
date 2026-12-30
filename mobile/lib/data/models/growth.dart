import 'catalog.dart';
import 'json_utils.dart';

/// Models for the growth surfaces: Gold, meal plans, dish rails, dine-out,
/// gift cards, referrals and support chat.
class GoldPlan {
  const GoldPlan({
    required this.id,
    required this.code,
    required this.name,
    this.tier = 'gold',
    this.tagline = '',
    this.price = 0,
    this.durationDays = 90,
    this.freeDeliveryAbove = 99,
    this.partnerDiscountPercent = 30,
    this.partnerDiscountCap = 150,
    this.priorityDelivery = true,
    this.surgeWaived = true,
    this.noDelayGuarantee = true,
    this.benefits = const [],
    this.badgeColor = '#C8A246',
  });

  final int id;
  final String code;
  final String name;
  final String tier;
  final String tagline;
  final double price;
  final int durationDays;
  final double freeDeliveryAbove;
  final double partnerDiscountPercent;
  final double partnerDiscountCap;
  final bool priorityDelivery;
  final bool surgeWaived;
  final bool noDelayGuarantee;
  final List<String> benefits;
  final String badgeColor;

  String get priceLabel => '₹${price.toStringAsFixed(0)}';
  String get periodLabel => durationDays >= 365 ? 'year' : '$durationDays days';
  String get perMonthLabel {
    final months = durationDays / 30;
    if (months <= 0) return '';
    return '₹${(price / months).toStringAsFixed(0)}/mo';
  }

  factory GoldPlan.fromJson(Map<String, dynamic> json) => GoldPlan(
        id: asInt(json['id']),
        code: asString(json['code']),
        name: asString(json['name']),
        tier: asString(json['tier'], 'gold'),
        tagline: asString(json['tagline']),
        price: asDouble(json['price']),
        durationDays: asInt(json['duration_days'], 90),
        freeDeliveryAbove: asDouble(json['free_delivery_above'], 99),
        partnerDiscountPercent: asDouble(json['partner_discount_percent'], 30),
        partnerDiscountCap: asDouble(json['partner_discount_cap'], 150),
        priorityDelivery: asBool(json['priority_delivery'], true),
        surgeWaived: asBool(json['surge_waived'], true),
        noDelayGuarantee: asBool(json['no_delay_guarantee'], true),
        benefits: asStringList(json['benefits']),
        badgeColor: asString(json['badge_color'], '#C8A246'),
      );
}

class Membership {
  const Membership({
    required this.id,
    required this.plan,
    this.status = 'active',
    this.autoRenew = true,
    this.daysLeft = 0,
    this.totalSaved = 0,
    this.ordersSaved = 0,
    this.expiresAt = '',
  });

  final int id;
  final GoldPlan plan;
  final String status;
  final bool autoRenew;
  final int daysLeft;
  final double totalSaved;
  final int ordersSaved;
  final String expiresAt;

  bool get isLive => status == 'active' && daysLeft >= 0;

  factory Membership.fromJson(Map<String, dynamic> json) => Membership(
        id: asInt(json['id']),
        plan: GoldPlan.fromJson(asMap(json['plan'])),
        status: asString(json['status'], 'active'),
        autoRenew: asBool(json['auto_renew'], true),
        daysLeft: asInt(json['days_left']),
        totalSaved: asDouble(json['total_saved']),
        ordersSaved: asInt(json['orders_saved']),
        expiresAt: asString(json['expires_at']),
      );
}

class MealPlan {
  const MealPlan({
    required this.id,
    required this.name,
    this.description = '',
    this.days = 5,
    this.mealsPerDay = 2,
    this.pricePerMeal = 0,
    this.totalPrice = 0,
    this.caloriesPerDay = 1400,
    this.tags = const [],
    this.image = '',
  });

  final int id;
  final String name;
  final String description;
  final int days;
  final int mealsPerDay;
  final double pricePerMeal;
  final double totalPrice;
  final int caloriesPerDay;
  final List<String> tags;
  final String image;

  factory MealPlan.fromJson(Map<String, dynamic> json) => MealPlan(
        id: asInt(json['id']),
        name: asString(json['name']),
        description: asString(json['description']),
        days: asInt(json['days'], 5),
        mealsPerDay: asInt(json['meals_per_day'], 2),
        pricePerMeal: asDouble(json['price_per_meal']),
        totalPrice: asDouble(json['total_price']),
        caloriesPerDay: asInt(json['calories_per_day'], 1400),
        tags: asStringList(json['tags']),
        image: asString(json['image']),
      );
}

/// A single dish shown in a discovery rail (budget, healthy, "what's on your
/// mind", for-you). Photos always come from the backend media pipeline.
class DishTile {
  const DishTile({
    required this.id,
    required this.name,
    required this.price,
    this.image = '',
    this.isVeg = true,
    this.calories,
    this.healthTags = '',
    this.restaurantName = '',
    this.restaurantSlug = '',
    this.rating = 0,
  });

  final int id;
  final String name;
  final double price;
  final String image;
  final bool isVeg;
  final int? calories;
  final String healthTags;
  final String restaurantName;
  final String restaurantSlug;
  final double rating;

  List<String> get tagList =>
      healthTags.isEmpty ? const [] : healthTags.split(',').where((e) => e.isNotEmpty).toList();

  factory DishTile.fromJson(Map<String, dynamic> json) => DishTile(
        id: asInt(json['id']),
        name: asString(json['name']),
        price: asDouble(json['price']),
        image: asString(json['image']),
        isVeg: asBool(json['is_veg'], true),
        calories: json['calories'] == null ? null : asInt(json['calories']),
        healthTags: asString(json['health_tags']),
        restaurantName: asString(json['restaurant_name']),
        restaurantSlug: asString(json['restaurant_slug']),
        rating: asDouble(json['rating']),
      );
}

class DishCollection {
  const DishCollection({
    required this.id,
    required this.slug,
    required this.title,
    this.subtitle = '',
    this.kind = 'mind',
    this.image = '',
    this.items = const [],
    this.itemCount = 0,
  });

  final int id;
  final String slug;
  final String title;
  final String subtitle;
  final String kind;
  final String image;
  final List<DishTile> items;
  final int itemCount;

  factory DishCollection.fromJson(Map<String, dynamic> json) => DishCollection(
        id: asInt(json['id']),
        slug: asString(json['slug']),
        title: asString(json['title']),
        subtitle: asString(json['subtitle']),
        kind: asString(json['kind'], 'mind'),
        image: asString(json['image']),
        items: parseList(json['items'], (m) => DishTile.fromJson(_menuItemAsTile(m))),
        itemCount: asInt(json['item_count']),
      );

  /// Collection items arrive as full menu items; flatten them into dish tiles.
  static Map<String, dynamic> _menuItemAsTile(Map<String, dynamic> m) => {
        'id': m['id'],
        'name': m['name'],
        'price': m['price'],
        'image': m['image'],
        'is_veg': m['is_veg'],
        'calories': m['calories'],
        'health_tags': m['health_tags'],
      };
}

class TableBooking {
  const TableBooking({
    required this.id,
    this.restaurantName = '',
    this.restaurantSlug = '',
    this.restaurantImage = '',
    this.bookingDate = '',
    this.slot = '',
    this.guests = 2,
    this.occasion = 'casual',
    this.status = 'confirmed',
    this.confirmationCode = '',
    this.notes = '',
  });

  final int id;
  final String restaurantName;
  final String restaurantSlug;
  final String restaurantImage;
  final String bookingDate;
  final String slot;
  final int guests;
  final String occasion;
  final String status;
  final String confirmationCode;
  final String notes;

  bool get isUpcoming => status == 'confirmed' || status == 'pending';

  factory TableBooking.fromJson(Map<String, dynamic> json) => TableBooking(
        id: asInt(json['id']),
        restaurantName: asString(json['restaurant_name']),
        restaurantSlug: asString(json['restaurant_slug']),
        restaurantImage: asString(json['restaurant_image']),
        bookingDate: asString(json['booking_date']),
        slot: asString(json['slot']),
        guests: asInt(json['guests'], 2),
        occasion: asString(json['occasion'], 'casual'),
        status: asString(json['status'], 'confirmed'),
        confirmationCode: asString(json['confirmation_code']),
        notes: asString(json['notes']),
      );
}

class GiftCard {
  const GiftCard({
    required this.id,
    required this.code,
    this.amount = 0,
    this.balance = 0,
    this.status = 'active',
    this.recipientName = '',
    this.message = '',
    this.expiresOn = '',
  });

  final int id;
  final String code;
  final double amount;
  final double balance;
  final String status;
  final String recipientName;
  final String message;
  final String expiresOn;

  factory GiftCard.fromJson(Map<String, dynamic> json) => GiftCard(
        id: asInt(json['id']),
        code: asString(json['code']),
        amount: asDouble(json['amount']),
        balance: asDouble(json['balance']),
        status: asString(json['status'], 'active'),
        recipientName: asString(json['recipient_name']),
        message: asString(json['message']),
        expiresOn: asString(json['expires_on']),
      );
}

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.body,
    this.isAgent = false,
    this.authorName = '',
  });

  final int id;
  final String body;
  final bool isAgent;
  final String authorName;

  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
        id: asInt(json['id']),
        body: asString(json['body']),
        isAgent: asBool(json['is_agent']),
        authorName: asString(json['author_name']),
      );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.subject,
    this.category = 'order',
    this.status = 'open',
    this.statusLabel = 'Open',
    this.messages = const [],
    this.orderNumber = '',
    this.resolution = '',
  });

  final int id;
  final String subject;
  final String category;
  final String status;
  final String statusLabel;
  final List<SupportMessage> messages;
  final String orderNumber;
  final String resolution;

  factory SupportTicket.fromJson(Map<String, dynamic> json) => SupportTicket(
        id: asInt(json['id']),
        subject: asString(json['subject']),
        category: asString(json['category'], 'order'),
        status: asString(json['status'], 'open'),
        statusLabel: asString(json['status_label'], 'Open'),
        messages: parseList(json['messages'], SupportMessage.fromJson),
        orderNumber: asString(json['order_number']),
        resolution: asString(json['resolution']),
      );
}

class ReferralInfo {
  const ReferralInfo({
    required this.code,
    this.shareMessage = '',
    this.referralReward = 100,
    this.refereeReward = 100,
    this.invitedCount = 0,
    this.earned = 0,
    this.friends = const [],
  });

  final String code;
  final String shareMessage;
  final double referralReward;
  final double refereeReward;
  final int invitedCount;
  final double earned;
  final List<Map<String, dynamic>> friends;

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => ReferralInfo(
        code: asString(json['code']),
        shareMessage: asString(json['share_message']),
        referralReward: asDouble(json['referral_reward'], 100),
        refereeReward: asDouble(json['referee_reward'], 100),
        invitedCount: asInt(json['invited_count']),
        earned: asDouble(json['earned']),
        friends: (json['friends'] is List)
            ? (json['friends'] as List).map((e) => asMap(e)).toList()
            : const [],
      );
}

/// Home-feed bundle for the new rails.
class HomeGrowth {
  const HomeGrowth({
    this.mind = const [],
    this.budgetItems = const [],
    this.budgetTitle = '',
    this.healthyItems = const [],
    this.mealPlans = const [],
    this.goldTeaser = '',
    this.goldPrice,
    this.goldCode,
    this.dineoutVenues = const [],
    this.dineoutTitle = '',
    this.forYouItems = const [],
    this.forYouHeadline = '',
    this.banners = const [],
  });

  final List<DishCollection> mind;
  final List<DishTile> budgetItems;
  final String budgetTitle;
  final List<DishTile> healthyItems;
  final List<MealPlan> mealPlans;
  final String goldTeaser;
  final double? goldPrice;
  final String? goldCode;
  final List<Restaurant> dineoutVenues;
  final String dineoutTitle;
  final List<DishTile> forYouItems;
  final String forYouHeadline;
  final List<dynamic> banners;
}
