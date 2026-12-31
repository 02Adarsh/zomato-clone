import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/router.dart';
import 'core/widgets/push_banner_host.dart';
import 'core/widgets/update_prompt.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/cart_repository.dart';
import 'data/repositories/notification_repository.dart';
import 'data/repositories/order_repository.dart';
import 'data/repositories/restaurant_repository.dart';
import 'data/repositories/update_repository.dart';
import 'state/auth_provider.dart';
import 'state/cart_provider.dart';
import 'state/home_provider.dart';
import 'state/location_provider.dart';
import 'state/notification_provider.dart';
import 'state/order_provider.dart';
import 'state/update_provider.dart';

/// Turns invisible layout/runtime failures into a readable card instead of a
/// blank or grey screen (release builds hide ErrorWidget text by default).
void installErrorBoundary() {
  ErrorWidget.builder = (details) {
    final message = details.exceptionAsString();
    return Material(
      color: Colors.white,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('😕  Something went wrong here',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                message.length > 400
                    ? '${message.substring(0, 400)}…'
                    : message,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
              ),
              if (kDebugMode && details.context != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${details.context}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF9CA3AF))),
                ),
            ],
          ),
        ),
      ),
    );
  };
}

class ZomatoApp extends StatefulWidget {
  const ZomatoApp({super.key});

  @override
  State<ZomatoApp> createState() => _ZomatoAppState();
}

class _ZomatoAppState extends State<ZomatoApp> {
  late final AuthProvider _auth;
  late final UpdateProvider _updates;
  late final GoRouterProxy _router;

  @override
  void initState() {
    super.initState();
    _auth = AuthProvider(AuthRepository());
    _updates = UpdateProvider(UpdateRepository());
    _router = GoRouterProxy(_auth);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updates.checkForUpdates();
    });
    // Restore the persisted session before the first frame so deep links
    // (e.g. opening /restaurant/x directly) still work when logged in.
    _auth.bootstrap();
  }

  @override
  void dispose() {
    _updates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _auth),
        ChangeNotifierProvider.value(value: _updates),
        ChangeNotifierProvider(
          create: (_) => LocationProvider()
            ..load()
            ..autoDetectIfNeeded(),
        ),
        ChangeNotifierProvider(create: (_) => CartProvider(CartRepository())),
        ChangeNotifierProvider(
            create: (_) =>
                HomeProvider(RestaurantRepository(), CartRepository())),
        ChangeNotifierProvider(create: (_) => OrderProvider(OrderRepository())),
        ChangeNotifierProvider(
            create: (_) => NotificationProvider(NotificationRepository())),
      ],
      child: MaterialApp.router(
        title: 'Zomato',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router.router,
        builder: (context, child) {
          final clamped = MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.9,
            maxScaleFactor: 1.25,
            child: UpdatePrompt(
              child: PushBannerHost(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
          // On a desktop browser the app is shown in a phone-sized frame so the
          // layout stays exactly the same as on the phone. On a phone browser
          // (or the installed APK) it fills the screen.
          if (!kIsWeb) return clamped;
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth <= 620) return clamped;
              final height = constraints.maxHeight.clamp(480.0, 940.0);
              final mq = MediaQuery.of(context);
              return ColoredBox(
                color: const Color(0xFF100C1C),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: SizedBox(
                        width: 412,
                        height: height,
                        child: MediaQuery(
                          data: mq.copyWith(size: Size(412, height)),
                          child: clamped,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Keeps a single GoRouter instance alive across rebuilds.
class GoRouterProxy {
  GoRouterProxy(this._auth);
  final AuthProvider _auth;
  late final router = AppRouter(_auth).router;
}
