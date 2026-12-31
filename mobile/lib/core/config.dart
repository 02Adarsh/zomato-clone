import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'server_probe.dart';

/// Single place to configure the app for every environment.
///
/// Override at build time:
///   flutter run --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1
class AppConfig {
  AppConfig._();

  static const String appName = 'Zomato';
  static const String appTagline = 'Discover great food around you';
  // Fallbacks for platforms where PackageInfo is unavailable (notably web).
  // Keep these in sync with pubspec.yaml when making a release.
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );
  static const int appBuildNumber = int.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: 1,
  );

  /// Google OAuth client ids (Google Cloud Console → Credentials).
  ///   Web client   : --dart-define=GOOGLE_CLIENT_ID=xxx.apps.googleusercontent.com
  ///   Android client: --dart-define=GOOGLE_SERVER_CLIENT_ID=xxx.apps.googleusercontent.com
  /// Leave empty to hide Google sign-in; email OTP login needs no setup.
  static const String googleClientId =
      String.fromEnvironment('GOOGLE_CLIENT_ID', defaultValue: '');
  static const String googleServerClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID', defaultValue: '');

  /// Production release builds use real email OTP only. Debug builds keep the
  /// older phone/Google flows for local development. You can also force it with
  /// --dart-define=EMAIL_ONLY_AUTH=true.
  static const bool emailOnlyAuth = bool.fromEnvironment(
    'EMAIL_ONLY_AUTH',
    defaultValue: !kDebugMode,
  );

  static const String _override = String.fromEnvironment('API_BASE_URL');
  static const String _prefsKey = 'api_base_url';

  /// Set from the in-app server switcher (or a saved preference) so a single
  /// APK can talk to an emulator, a USB-tethered phone or a LAN server.
  static String? _runtimeBaseUrl;
  static String? get runtimeBaseUrl => _runtimeBaseUrl;

  /// Resolves the Django base URL: runtime override → build-time define →
  /// sensible platform default.
  static String get apiBaseUrl {
    final runtime = _runtimeBaseUrl;
    if (runtime != null && runtime.isNotEmpty) return runtime;
    if (_override.isNotEmpty) return _override;
    return defaultApiBaseUrl;
  }

  /// The platform default, ignoring any override.
  static String get defaultApiBaseUrl {
    if (kIsWeb) {
      final host = Uri.base.host;
      final port = Uri.base.hasPort
          ? Uri.base.port
          : (Uri.base.scheme == 'https' ? 443 : 80);
      // Served by Django itself → same origin is the API origin.
      if (port == 8000) return '${Uri.base.origin}/api/v1';
      // `flutter run -d chrome` serves on a random port; Django dev server is on 8000.
      if (host == 'localhost' || host == '127.0.0.1') {
        return 'http://localhost:8000/api/v1';
      }
      // Everywhere else (including the Django-served build and production behind
      // a reverse proxy) the API is same-origin — no CORS, no mixed content.
      return '${Uri.base.origin}/api/v1';
    }
    // Android emulator reaches the host machine through 10.0.2.2
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api/v1';
    }
    return 'http://localhost:8000/api/v1';
  }

  /// Candidate API base URLs to probe at startup, best first.
  static List<String> get baseUrlCandidates {
    final list = <String>[];
    final saved = _runtimeBaseUrl;
    if (saved != null && saved.isNotEmpty) list.add(saved);
    if (_override.isNotEmpty) list.add(_override);
    if (kIsWeb) {
      list.add(defaultApiBaseUrl);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      // USB-tethered device (adb reverse) first, then the emulator alias.
      list.addAll(const [
        'http://localhost:8000/api/v1',
        'http://10.0.2.2:8000/api/v1',
      ]);
    } else {
      list.add(defaultApiBaseUrl);
    }
    return list.toSet().toList();
  }

  /// Ping /health/ on every candidate and adopt the first one that answers.
  ///
  /// This is what makes one APK work over USB (adb reverse), on an emulator and
  /// against a LAN server without rebuilding. Returns true when a server was found.
  static Future<bool> autoDetectServer() async {
    for (final candidate in baseUrlCandidates) {
      final ok = await probeHealth(candidate);
      if (ok) {
        _runtimeBaseUrl = candidate;
        return true;
      }
    }
    return false;
  }

  /// Restore a base URL the user saved from the in-app switcher.
  static Future<void> loadSavedBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.isNotEmpty) _runtimeBaseUrl = saved;
    } catch (_) {
      // prefs unavailable (fresh install, restricted platform) — ignore
    }
  }

  /// Persist a new base URL. Passing null/empty restores the platform default.
  static Future<void> setRuntimeBaseUrl(String? raw) async {
    final cleaned = (raw ?? '').trim();
    _runtimeBaseUrl = cleaned.isEmpty ? null : normaliseBaseUrl(cleaned);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_runtimeBaseUrl == null) {
        await prefs.remove(_prefsKey);
      } else {
        await prefs.setString(_prefsKey, _runtimeBaseUrl!);
      }
    } catch (_) {
      // non-fatal: the override still applies for this session
    }
  }

  /// Accepts `192.168.1.5:8000`, `http://host:8000` or a full `.../api/v1`.
  static String normaliseBaseUrl(String raw) {
    var value = raw.trim().replaceAll(RegExp(r'\s+'), '');
    if (value.isEmpty) return value;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (!value.endsWith('/api/v1')) value = '$value/api/v1';
    return value;
  }

  /// Absolute URL helper: the API returns relative /media/... paths.
  static String mediaUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    final root = apiBaseUrl.replaceAll('/api/v1', '');
    return path.startsWith('/') ? '$root$path' : '$root/$path';
  }

  static const Duration connectTimeout = Duration(seconds: 8);
  static const double defaultLat = 25.6093; // Patna
  static const double defaultLng = 85.1235;
}
