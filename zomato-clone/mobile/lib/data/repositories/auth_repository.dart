import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/token_storage.dart';
import '../models/json_utils.dart';
import '../models/social.dart';
import '../models/user.dart';

class AuthRepository {
  final ApiClient _api = ApiClient.instance;

  /// True when the number already has an account (password flow available).
  Future<Map<String, dynamic>> checkPhone(String phone) async {
    final data = await _api.get('/auth/check-phone/', query: {'phone': phone});
    return asMap(data);
  }

  /// Returns the OTP in development (the API echoes it back when
  /// OTP_DEBUG_RETURN=True) and null in production where SMS is used.
  Future<String?> sendOtp(String phone) async {
    final data = asMap(await _api
        .post('/auth/otp/send/', data: {'phone': phone, 'purpose': 'login'}));
    return data['debug_otp'] as String?;
  }

  Future<AppUser> verifyOtp(
      {required String phone, required String code, String? name}) async {
    final data = asMap(await _api.post('/auth/otp/verify/', data: {
      'phone': phone,
      'code': code,
      if (name != null && name.isNotEmpty) 'name': name,
    }));
    await _persistSession(data);
    return AppUser.fromJson(asMap(data['user']));
  }

  /// Ask the backend to email a 6-digit login code.
  Future<({String email, bool existingUser, String? debugOtp})> requestEmailOtp(
    String email,
  ) async {
    final data = asMap(await _api.post('/auth/email-otp/request/', data: {
      'email': email.trim(),
    }));
    return (
      email: '${data['email'] ?? email}'.trim().toLowerCase(),
      existingUser: data['existing_user'] == true,
      debugOtp: data['debug_otp']?.toString(),
    );
  }

  /// Verify the emailed code. Throws [EmailOtpNeedsPhone] on a brand-new email.
  Future<AppUser> verifyEmailOtp({
    required String email,
    required String code,
    String? phone,
    String? name,
    String? password,
  }) async {
    final data = asMap(await _api.post('/auth/email-otp/verify/', data: {
      'email': email.trim(),
      'code': code.trim(),
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (name != null && name.isNotEmpty) 'name': name,
      if (password != null && password.isNotEmpty) 'password': password,
    }));
    if (data['needs_phone'] == true) {
      throw EmailOtpNeedsPhone('${data['email'] ?? email}');
    }
    await _persistSession(data);
    return AppUser.fromJson(asMap(data['user']));
  }

  /// Google sign-in: exchange the device ID token for an app session.
  Future<AppUser> loginWithGoogle({
    required String idToken,
    String? phone,
    String? name,
  }) async {
    final data = asMap(await _api.post('/auth/google/', data: {
      'id_token': idToken,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (name != null && name.isNotEmpty) 'name': name,
    }));
    if (data['needs_phone'] == true) {
      throw EmailOtpNeedsPhone('${data['email'] ?? ''}',
          isGoogle: true, name: name);
    }
    await _persistSession(data);
    return AppUser.fromJson(asMap(data['user']));
  }

  Future<AppUser> loginWithPassword(
      {required String phone, required String password}) async {
    final data = asMap(await _api.post('/auth/login/', data: {
      'phone': phone,
      'password': password,
    }));
    await _persistSession(data);
    return AppUser.fromJson(asMap(data['user']));
  }

  /// Email + password login. This is intentionally separate from the legacy
  /// phone login so production can remain email-only.
  Future<AppUser> loginWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final data = asMap(await _api.post('/auth/email-login/', data: {
      'email': email.trim(),
      'password': password,
    }));
    await _persistSession(data);
    return AppUser.fromJson(asMap(data['user']));
  }

  /// Request a password-reset email. Returns the debug code only when the
  /// backend explicitly enables OTP_DEBUG_RETURN in DEBUG mode.
  Future<String?> requestPasswordReset(String email) async {
    final data = asMap(await _api.post('/auth/password/forgot/', data: {
      'email': email.trim(),
    }));
    return data['debug_otp']?.toString();
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _api.post('/auth/password/reset/', data: {
      'email': email.trim(),
      'code': code.trim(),
      'new_password': newPassword,
    });
  }

  Future<AppUser> register({
    required String phone,
    required String name,
    String? email,
    String? password,
    String? referralCode,
  }) async {
    final data = asMap(await _api.post('/auth/register/', data: {
      'phone': phone,
      'name': name,
      if (email != null && email.isNotEmpty) 'email': email,
      if (password != null && password.isNotEmpty) 'password': password,
      if (referralCode != null && referralCode.isNotEmpty)
        'referral_code': referralCode,
    }));
    if (data['tokens'] is Map) {
      await _persistSession(data);
      return AppUser.fromJson(asMap(data['user']));
    }
    // Account created but OTP verification still pending.
    throw ApiException(
        'Account created. Please verify the OTP we sent to $phone.',
        code: 'otp_required');
  }

  Future<AppUser> me() async {
    final data = asMap(await _api.get('/me/'));
    await TokenStorage.instance.saveUser(data);
    return AppUser.fromJson(data);
  }

  Future<AppUser> updateProfile(
      {String? name, String? email, String? fcmToken}) async {
    final data = asMap(await _api.patch('/me/', data: {
      if (name != null) 'name': name,
      if (email != null) 'email': email,
      if (fcmToken != null) 'fcm_token': fcmToken,
    }));
    await TokenStorage.instance.saveUser(data);
    return AppUser.fromJson(data);
  }

  Future<AppUser> uploadAvatar(String filePath) async {
    final data = asMap(await _api.postForm('/me/', {},
        filePath: filePath, fileField: 'avatar'));
    await TokenStorage.instance.saveUser(data);
    return AppUser.fromJson(data);
  }

  Future<void> logout() async {
    final refresh = TokenStorage.instance.refreshToken;
    try {
      if (refresh != null) {
        await _api.post('/auth/logout/', data: {'refresh': refresh});
      }
    } catch (_) {
      // even if the network call fails we still clear the local session
    }
    await TokenStorage.instance.clear();
  }

  Future<void> _persistSession(Map<String, dynamic> data) async {
    final tokens = asMap(data['tokens']);
    await TokenStorage.instance.saveTokens(
      access: tokens['access'] as String?,
      refresh: tokens['refresh'] as String?,
    );
    final user = asMap(data['user']);
    if (user.isNotEmpty) await TokenStorage.instance.saveUser(user);
  }

  // --------------------------------------------------------------- addresses
  Future<List<AddressModel>> addresses() async {
    final data = await _api.get('/addresses/');
    if (data is List) {
      return data.map((e) => AddressModel.fromJson(asMap(e))).toList();
    }
    return [];
  }

  Future<AddressModel> createAddress(AddressModel address) async {
    final data =
        asMap(await _api.post('/addresses/', data: address.toRequest()));
    return AddressModel.fromJson(data);
  }

  Future<AddressModel> updateAddress(AddressModel address) async {
    final data = asMap(await _api.patch('/addresses/${address.id}/',
        data: address.toRequest()));
    return AddressModel.fromJson(data);
  }

  Future<void> deleteAddress(int id) async {
    await _api.delete('/addresses/$id/');
  }

  Future<void> setDefaultAddress(int id) async {
    await _api.post('/addresses/$id/set_default/');
  }

  Future<WalletSummary> wallet() async {
    final data = asMap(await _api.get('/wallet/'));
    return WalletSummary.fromJson(data);
  }

  Future<double> topUpWallet(double amount) async {
    final data = asMap(await _api.post('/wallet/', data: {'amount': amount}));
    return asDouble(data['balance']);
  }
}

/// Thrown when a first-time Google / email login still needs a mobile number.
class EmailOtpNeedsPhone implements Exception {
  EmailOtpNeedsPhone(this.email, {this.isGoogle = false, this.name});
  final String email;
  final bool isGoogle;
  final String? name;
  @override
  String toString() => 'Mobile number required to finish signup';
}
