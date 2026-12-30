import 'json_utils.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.phone,
    required this.name,
    this.email = '',
    this.role = 'customer',
    this.avatarUrl,
    this.walletBalance = 0,
    this.loyaltyPoints = 0,
    this.referralCode = '',
    this.defaultAddress,
  });

  final int id;
  final String phone;
  final String name;
  final String email;
  final String role;
  final String? avatarUrl;
  final double walletBalance;
  final int loyaltyPoints;
  final String referralCode;
  final AddressModel? defaultAddress;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'Z';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get firstName => name.trim().isEmpty ? 'there' : name.trim().split(' ').first;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: asInt(json['id']),
        phone: asString(json['phone']),
        name: asString(json['name']),
        email: asString(json['email']),
        role: asString(json['role'], 'customer'),
        avatarUrl: json['avatar_url'] as String?,
        walletBalance: asDouble(json['wallet_balance']),
        loyaltyPoints: asInt(json['loyalty_points']),
        referralCode: asString(json['referral_code']),
        defaultAddress: json['default_address'] is Map
            ? AddressModel.fromJson(asMap(json['default_address']))
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'name': name,
        'email': email,
        'role': role,
        'avatar_url': avatarUrl,
        'wallet_balance': walletBalance,
        'loyalty_points': loyaltyPoints,
        'referral_code': referralCode,
        'default_address': defaultAddress?.toJson(),
      };

  AppUser copyWith({String? name, String? email, double? walletBalance}) => AppUser(
        id: id,
        phone: phone,
        name: name ?? this.name,
        email: email ?? this.email,
        role: role,
        avatarUrl: avatarUrl,
        walletBalance: walletBalance ?? this.walletBalance,
        loyaltyPoints: loyaltyPoints,
        referralCode: referralCode,
        defaultAddress: defaultAddress,
      );
}

class AddressModel {
  const AddressModel({
    required this.id,
    required this.label,
    required this.line1,
    this.line2 = '',
    this.city = 'Patna',
    this.state = 'Bihar',
    this.pincode = '',
    this.receiverName = '',
    this.receiverPhone = '',
    this.latitude,
    this.longitude,
    this.isDefault = false,
    this.fullAddress = '',
  });

  final int id;
  final String label;
  final String line1;
  final String line2;
  final String city;
  final String state;
  final String pincode;
  final String receiverName;
  final String receiverPhone;
  final double? latitude;
  final double? longitude;
  final bool isDefault;
  final String fullAddress;

  String get title {
    switch (label) {
      case 'home':
        return 'Home';
      case 'work':
        return 'Work';
      default:
        return 'Other';
    }
  }

  String get subtitle {
    final parts = [line1, if (line2.isNotEmpty) line2, city, pincode]
        .where((e) => e.trim().isNotEmpty)
        .join(', ');
    return parts;
  }

  factory AddressModel.fromJson(Map<String, dynamic> json) => AddressModel(
        id: asInt(json['id']),
        label: asString(json['label'], 'home'),
        line1: asString(json['line1']),
        line2: asString(json['line2']),
        city: asString(json['city'], 'Patna'),
        state: asString(json['state'], 'Bihar'),
        pincode: asString(json['pincode']),
        receiverName: asString(json['receiver_name']),
        receiverPhone: asString(json['receiver_phone']),
        latitude: json['latitude'] == null ? null : asDouble(json['latitude']),
        longitude: json['longitude'] == null ? null : asDouble(json['longitude']),
        isDefault: asBool(json['is_default']),
        fullAddress: asString(json['full_address']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'line1': line1,
        'line2': line2,
        'city': city,
        'state': state,
        'pincode': pincode,
        'receiver_name': receiverName,
        'receiver_phone': receiverPhone,
        'latitude': latitude,
        'longitude': longitude,
        'is_default': isDefault,
        'full_address': fullAddress,
      };

  Map<String, dynamic> toRequest() => {
        'label': label,
        'line1': line1,
        'line2': line2,
        'city': city,
        'state': state,
        'pincode': pincode,
        'receiver_name': receiverName,
        'receiver_phone': receiverPhone,
        'latitude': latitude,
        'longitude': longitude,
        'is_default': isDefault,
      };
}
