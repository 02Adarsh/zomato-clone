import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'config.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/email_login_screen.dart';
import '../features/auth/otp_screen.dart';
import '../features/auth/password_reset_screen.dart';
import '../features/cart/cart_screen.dart';
import '../features/checkout/checkout_screen.dart';
import '../features/checkout/payment_methods_screen.dart';
import '../features/dining/dineout_screen.dart';
import '../features/discovery/discovery_screen.dart';
import '../features/gold/gold_screen.dart';
import '../features/rewards/gift_cards_screen.dart';
import '../features/rewards/referral_screen.dart';
import '../features/support/support_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/main_shell.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/orders/rate_order_screen.dart';
import '../features/orders/tracking_screen.dart';
import '../features/partner/partner_screen.dart';
import '../features/profile/addresses_screen.dart';
import '../features/profile/misc_screens.dart';
import '../features/profile/profile_screen.dart';
import '../features/restaurant/restaurant_screen.dart';
import '../features/rider/rider_screen.dart';
import '../features/search/explore_screen.dart';
import '../features/splash/splash_screen.dart';
import '../state/auth_provider.dart';

class AppRouter {
  AppRouter(this.auth);
  final AuthProvider auth;

  static const _publicRoutes = {
    '/',
    '/onboarding',
    '/login',
    '/otp',
    '/email-login',
    '/password-reset'
  };

  GoRouter get router => GoRouter(
        initialLocation: '/',
        refreshListenable: auth,
        redirect: (context, state) {
          final path = state.matchedLocation;
          final loggedIn = auth.isLoggedIn;
          final isPublic = _publicRoutes.contains(path);

          // A release APK must not expose the legacy phone OTP screen through
          // a deep link, even though its backend endpoint is disabled too.
          if (AppConfig.emailOnlyAuth && path == '/otp') return '/email-login';

          // Wait for the token/refresh check before deciding where to go.
          if (auth.status == AuthStatus.unknown) {
            return path == '/' ? null : '/';
          }
          if (!loggedIn && !isPublic) return '/login';
          final role = auth.user?.role;
          if (loggedIn &&
              (path == '/login' ||
                  path == '/email-login' ||
                  path == '/onboarding')) {
            // Restaurant owners land in the partner app, customers in the app.
            if (role == 'restaurant') return '/partner';
            if (role == 'delivery') return '/rider';
            return '/home';
          }
          // Keep each role on its own side of the product.
          if (loggedIn &&
              role == 'restaurant' &&
              !path.startsWith('/partner')) {
            return '/partner';
          }
          if (loggedIn &&
              role != null &&
              role != 'restaurant' &&
              path == '/partner') {
            return '/home';
          }
          if (loggedIn && role == 'delivery' && !path.startsWith('/rider')) {
            return '/rider';
          }
          return null;
        },
        routes: [
          GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
          GoRoute(
              path: '/onboarding',
              builder: (context, state) => const OnboardingScreen()),
          GoRoute(
            path: '/login',
            builder: (context, state) => AppConfig.emailOnlyAuth
                ? const EmailLoginScreen()
                : const LoginScreen(),
          ),
          GoRoute(
            path: '/otp',
            builder: (context, state) =>
                OtpScreen(phone: state.extra as String? ?? ''),
          ),
          ShellRoute(
            builder: (context, state, child) => MainShell(
              location: state.matchedLocation,
              child: child,
            ),
            routes: [
              GoRoute(
                  path: '/home',
                  builder: (context, state) => const HomeScreen()),
              GoRoute(
                  path: '/explore',
                  builder: (context, state) => const ExploreScreen()),
              // Banner deep links still point at the classic path.
              GoRoute(
                  path: '/restaurants',
                  builder: (context, state) => const ExploreScreen()),
              GoRoute(
                  path: '/orders',
                  builder: (context, state) => const OrdersScreen()),
              GoRoute(
                  path: '/profile',
                  builder: (context, state) => const ProfileScreen()),
            ],
          ),
          GoRoute(
            path: '/restaurant/:slug',
            builder: (context, state) =>
                RestaurantScreen(slug: state.pathParameters['slug'] ?? ''),
          ),
          GoRoute(
              path: '/cart', builder: (context, state) => const CartScreen()),
          GoRoute(
            path: '/payment-methods',
            builder: (context, state) => PaymentMethodsScreen(
              total: state.uri.queryParameters['total'],
            ),
          ),
          GoRoute(
              path: '/partner',
              builder: (context, state) => const PartnerScreen()),
          GoRoute(
              path: '/rider', builder: (context, state) => const RiderScreen()),
          GoRoute(
              path: '/email-login',
              builder: (context, state) => const EmailLoginScreen()),
          GoRoute(
            path: '/password-reset',
            builder: (context, state) => const PasswordResetScreen(),
          ),
          GoRoute(
              path: '/checkout',
              builder: (context, state) => const CheckoutScreen()),
          GoRoute(
            path: '/rate/:orderId',
            builder: (context, state) {
              final extra = state.extra is Map ? state.extra as Map : const {};
              return RateOrderScreen(
                orderId:
                    int.tryParse(state.pathParameters['orderId'] ?? '0') ?? 0,
                restaurantName: '${extra['restaurant'] ?? 'Restaurant'}',
                riderName: '${extra['rider'] ?? ''}',
              );
            },
          ),
          GoRoute(
            path: '/track/:id',
            builder: (context, state) => TrackingScreen(
                orderId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
          ),
          GoRoute(
              path: '/addresses',
              builder: (context, state) => const AddressesScreen()),
          GoRoute(
              path: '/notifications',
              builder: (context, state) => const NotificationsScreen()),
          GoRoute(
              path: '/favorites',
              builder: (context, state) => const FavoritesScreen()),
          GoRoute(
              path: '/wallet',
              builder: (context, state) => const WalletScreen()),
          GoRoute(
              path: '/offers',
              builder: (context, state) => const OffersScreen()),
          GoRoute(
              path: '/gold', builder: (context, state) => const GoldScreen()),
          GoRoute(
            path: '/budget',
            builder: (context, state) =>
                const DiscoveryScreen(mode: DiscoveryMode.budget),
          ),
          GoRoute(
            path: '/healthy',
            builder: (context, state) =>
                const DiscoveryScreen(mode: DiscoveryMode.healthy),
          ),
          GoRoute(
            path: '/for-you',
            builder: (context, state) =>
                const DiscoveryScreen(mode: DiscoveryMode.forYou),
          ),
          GoRoute(
            path: '/collection/:slug',
            builder: (context, state) {
              final extra = state.extra;
              final map = extra is Map ? extra : const {};
              return DiscoveryScreen(
                mode: DiscoveryMode.collection,
                slug: state.pathParameters['slug'] ?? '',
                title: map['title'] as String?,
                subtitle: map['subtitle'] as String?,
              );
            },
          ),
          GoRoute(
              path: '/dineout',
              builder: (context, state) => const DineoutScreen()),
          GoRoute(
              path: '/gift-cards',
              builder: (context, state) => const GiftCardsScreen()),
          GoRoute(
              path: '/referral',
              builder: (context, state) => const ReferralScreen()),
          GoRoute(
            path: '/support',
            builder: (context, state) => SupportScreen(
              orderId: int.tryParse(state.uri.queryParameters['order'] ?? ''),
            ),
          ),
        ],
        errorBuilder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Not found')),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('🍽️', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 12),
                Text('No route for ${state.matchedLocation}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => context.go('/home'),
                  child: const Text('Go home'),
                ),
              ],
            ),
          ),
        ),
      );
}
