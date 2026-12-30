import 'json_utils.dart';

class Coupon {
  const Coupon({
    required this.id,
    required this.code,
    required this.title,
    this.description = '',
    this.headline = '',
    this.discountType = 'percent',
    this.value = 0,
    this.maxDiscount,
    this.minOrder = 0,
    this.bannerColor = '#E23744',
    this.restaurantName,
    this.validTo = '',
  });

  final int id;
  final String code;
  final String title;
  final String description;
  final String headline;
  final String discountType;
  final double value;
  final double? maxDiscount;
  final double minOrder;
  final String bannerColor;
  final String? restaurantName;
  final String validTo;

  factory Coupon.fromJson(Map<String, dynamic> json) => Coupon(
        id: asInt(json['id']),
        code: asString(json['code']),
        title: asString(json['title']),
        description: asString(json['description']),
        headline: asString(json['headline']),
        discountType: asString(json['discount_type'], 'percent'),
        value: asDouble(json['value']),
        maxDiscount: json['max_discount'] == null ? null : asDouble(json['max_discount']),
        minOrder: asDouble(json['min_order']),
        bannerColor: asString(json['banner_color'], '#E23744'),
        restaurantName: json['restaurant_name'] as String?,
        validTo: asString(json['valid_to']),
      );
}

class OfferBanner {
  const OfferBanner({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.image = '',
    this.backgroundColor = '#E23744',
    this.textColor = '#FFFFFF',
    this.couponCode,
    this.ctaLabel = '',
    this.deepLink = '',
  });

  final int id;
  final String title;
  final String subtitle;
  final String image;
  final String backgroundColor;
  final String textColor;
  final String? couponCode;
  final String ctaLabel;
  final String deepLink;

  factory OfferBanner.fromJson(Map<String, dynamic> json) => OfferBanner(
        id: asInt(json['id']),
        title: asString(json['title']),
        subtitle: asString(json['subtitle']),
        image: asString(json['image']),
        backgroundColor: asString(json['background_color'], '#E23744'),
        textColor: asString(json['text_color'], '#FFFFFF'),
        couponCode: json['coupon_code'] as String?,
        ctaLabel: asString(json['cta_label']),
        deepLink: asString(json['deep_link']),
      );
}
