import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists JWTs + the last signed-in user so the app can boot straight into
/// the home screen.
class TokenStorage {
  TokenStorage._();
  static final TokenStorage instance = TokenStorage._();

  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _kUser = 'cached_user';
  static const _kOnboarded = 'onboarded';
  static const _kCity = 'selected_city';

  String? accessToken;
  String? refreshToken;
  Map<String, dynamic>? cachedUser;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    accessToken = prefs.getString(_kAccess);
    refreshToken = prefs.getString(_kRefresh);
    final raw = prefs.getString(_kUser);
    if (raw != null) {
      try {
        cachedUser = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {
        cachedUser = null;
      }
    }
  }

  Future<void> saveTokens({String? access, String? refresh}) async {
    final prefs = await SharedPreferences.getInstance();
    if (access != null) {
      accessToken = access;
      await prefs.setString(_kAccess, access);
    }
    if (refresh != null) {
      refreshToken = refresh;
      await prefs.setString(_kRefresh, refresh);
    }
  }

  Future<void> saveUser(Map<String, dynamic> user) async {
    cachedUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUser, jsonEncode(user));
  }

  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
    cachedUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccess);
    await prefs.remove(_kRefresh);
    await prefs.remove(_kUser);
  }

  bool get isLoggedIn => (accessToken ?? '').isNotEmpty;

  Future<bool> isOnboarded() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kOnboarded) ?? false;
  }

  Future<void> setOnboarded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnboarded, true);
  }

  Future<String> city() async => await cityOrNull() ?? 'Patna';

  /// null when the user has never picked a city (first launch).
  Future<String?> cityOrNull() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kCity);
    return (saved == null || saved.isEmpty) ? null : saved;
  }

  Future<void> setCity(String city) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCity, city);
  }
}
