import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'core/api/api_client.dart';
import 'core/config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Clean URLs (/restaurants/spicy-bites) instead of /#/... so web deep links,
  // shares and browser back/forward all behave like a normal website.
  if (kIsWeb) usePathUrlStrategy();

  // An APK might have been pointed at a different server from the login screen.
  await AppConfig.loadSavedBaseUrl();
  if (!kIsWeb) {
    // USB (adb reverse) / emulator / LAN — pick whichever backend answers.
    await AppConfig.autoDetectServer();
  }
  ApiClient.instance.updateBaseUrl(AppConfig.apiBaseUrl);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark),
  );
  installErrorBoundary();
  runApp(const ZomatoApp());
}
