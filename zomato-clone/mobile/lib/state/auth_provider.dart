import 'package:flutter/foundation.dart';

import '../core/api/api_exception.dart';
import '../core/api/token_storage.dart';
import '../data/models/social.dart';
import '../data/models/user.dart';
import '../data/repositories/auth_repository.dart';

enum AuthStatus { unknown, loggedOut, loggedIn }

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._repo);

  final AuthRepository _repo;

  AuthStatus status = AuthStatus.unknown;
  AppUser? user;
  List<AddressModel> addresses = [];
  AddressModel? selectedAddress;
  WalletSummary? wallet;
  bool loading = false;
  String? error;

  bool get isLoggedIn => status == AuthStatus.loggedIn;

  bool _bootstrapped = false;

  /// Called once at boot: restores the session from disk, then revalidates.
  /// Idempotent, so it is safe to call from both the app and the splash screen.
  Future<void> bootstrap() async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    await TokenStorage.instance.load();
    if (!TokenStorage.instance.isLoggedIn) {
      status = AuthStatus.loggedOut;
      notifyListeners();
      return;
    }
    final cached = TokenStorage.instance.cachedUser;
    if (cached != null) {
      user = AppUser.fromJson(cached);
      status = AuthStatus.loggedIn;
      notifyListeners();
    }
    await refreshProfile(silent: true);
  }

  Future<void> refreshProfile({bool silent = false}) async {
    if (!TokenStorage.instance.isLoggedIn) return;
    try {
      user = await _repo.me();
      status = AuthStatus.loggedIn;
      await loadAddresses();
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.statusCode == 401) {
        status = AuthStatus.loggedOut;
        user = null;
      } else if (!silent) {
        error = e.message;
      }
    } finally {
      notifyListeners();
    }
  }

  String? lastDebugOtp;

  Future<bool> sendOtp(String phone) async {
    _begin();
    try {
      lastDebugOtp = await _repo.sendOtp(phone);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<bool> verifyOtp(
      {required String phone, required String code, String? name}) async {
    _begin();
    try {
      user = await _repo.verifyOtp(phone: phone, code: code, name: name);
      status = AuthStatus.loggedIn;
      await loadAddresses();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  /// ---- Email (Gmail) OTP login -------------------------------------
  String? pendingEmail;
  String? lastEmailDebugOtp;
  bool pendingEmailExistingUser = false;
  bool needsPhoneForSignup = false;

  Future<bool> requestEmailOtp(String email) async {
    _begin();
    try {
      final result = await _repo.requestEmailOtp(email);
      pendingEmail = result.email;
      pendingEmailExistingUser = result.existingUser;
      lastEmailDebugOtp = result.debugOtp;
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  /// Returns 'ok', 'needs_phone' or 'error'.
  Future<String> verifyEmailOtp({
    required String email,
    required String code,
    String? phone,
    String? name,
    String? password,
  }) async {
    _begin();
    try {
      user = await _repo.verifyEmailOtp(
        email: email,
        code: code,
        phone: phone,
        name: name,
        password: password,
      );
      status = AuthStatus.loggedIn;
      needsPhoneForSignup = false;
      await loadAddresses();
      return 'ok';
    } on EmailOtpNeedsPhone catch (e) {
      needsPhoneForSignup = true;
      pendingEmail = e.email;
      return 'needs_phone';
    } on ApiException catch (e) {
      error = e.message;
      return 'error';
    } finally {
      _end();
    }
  }

  /// ---- Google sign-in ----------------------------------------------
  Future<String> loginWithGoogleIdToken(String idToken,
      {String? phone, String? name}) async {
    _begin();
    try {
      user = await _repo.loginWithGoogle(
          idToken: idToken, phone: phone, name: name);
      status = AuthStatus.loggedIn;
      needsPhoneForSignup = false;
      await loadAddresses();
      return 'ok';
    } on EmailOtpNeedsPhone catch (e) {
      needsPhoneForSignup = true;
      pendingEmail = e.email;
      return 'needs_phone';
    } on ApiException catch (e) {
      error = e.message;
      return 'error';
    } finally {
      _end();
    }
  }

  Future<bool> loginWithPassword(
      {required String phone, required String password}) async {
    _begin();
    try {
      user = await _repo.loginWithPassword(phone: phone, password: password);
      status = AuthStatus.loggedIn;
      await loadAddresses();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<bool> loginWithEmailPassword({
    required String email,
    required String password,
  }) async {
    _begin();
    try {
      user =
          await _repo.loginWithEmailPassword(email: email, password: password);
      status = AuthStatus.loggedIn;
      needsPhoneForSignup = false;
      await loadAddresses();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  String? lastPasswordResetDebugOtp;

  Future<bool> requestPasswordReset(String email) async {
    _begin();
    try {
      lastPasswordResetDebugOtp = await _repo.requestPasswordReset(email);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    _begin();
    try {
      await _repo.resetPassword(
        email: email,
        code: code,
        newPassword: newPassword,
      );
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<bool> checkPhoneHasPassword(String phone) async {
    try {
      final data = await _repo.checkPhone(phone);
      return data['has_password'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateProfile({String? name, String? email}) async {
    _begin();
    try {
      user = await _repo.updateProfile(name: name, email: email);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<void> loadAddresses() async {
    if (!TokenStorage.instance.isLoggedIn) return;
    try {
      addresses = await _repo.addresses();
      if (addresses.isNotEmpty) {
        selectedAddress = addresses.firstWhere(
          (a) => a.isDefault,
          orElse: () => addresses.first,
        );
      }
    } on ApiException catch (_) {
      addresses = [];
    }
    notifyListeners();
  }

  void selectAddress(AddressModel address) {
    selectedAddress = address;
    notifyListeners();
  }

  Future<bool> saveAddress(AddressModel address) async {
    _begin();
    try {
      if (address.id == 0) {
        await _repo.createAddress(address);
      } else {
        await _repo.updateAddress(address);
      }
      await loadAddresses();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      _end();
    }
  }

  Future<void> deleteAddress(int id) async {
    try {
      await _repo.deleteAddress(id);
    } catch (_) {}
    await loadAddresses();
  }

  Future<void> setDefaultAddress(int id) async {
    try {
      await _repo.setDefaultAddress(id);
    } catch (_) {}
    await loadAddresses();
  }

  Future<void> loadWallet() async {
    try {
      wallet = await _repo.wallet();
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> topUpWallet(double amount) async {
    try {
      final balance = await _repo.topUpWallet(amount);
      if (user != null) user = user!.copyWith(walletBalance: balance);
      await loadWallet();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    user = null;
    addresses = [];
    selectedAddress = null;
    wallet = null;
    status = AuthStatus.loggedOut;
    notifyListeners();
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  void _begin() {
    loading = true;
    error = null;
    notifyListeners();
  }

  void _end() {
    loading = false;
    notifyListeners();
  }
}
