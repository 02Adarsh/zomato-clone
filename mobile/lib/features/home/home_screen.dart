import 'dart:async';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/catalog.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/cart_bar.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/dish_card.dart';
import '../../core/voice/voice_search.dart';
import '../../core/widgets/featured_card.dart';
import '../../core/widgets/restaurant_card.dart';
import '../../core/widgets/zomato_filters.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/zomato_nav.dart';
import '../gold/gold_screen.dart';
import '../../data/models/promo.dart';
import '../../data/models/user.dart';
import '../../state/auth_provider.dart';
import '../../state/cart_provider.dart';
import '../../state/home_provider.dart';
import '../../state/location_provider.dart';
import '../../state/notification_provider.dart';
import '../../state/order_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Zomato rotates the search hint: Search "chaat", Search "biryani"...
  static const List<String> _searchHints = [
    'chaat',
    'biryani',
    'pizza',
    'paneer',
    'burger',
    'momos',
  ];
  int _hintIndex = 0;
  Timer? _hintTimer;
  final PageController _bannerController = PageController();
  Timer? _bannerTimer;
  int _bannerIndex = 0;

  @override
  void initState() {
    _hintTimer = Timer.periodic(const Duration(milliseconds: 3200), (_) {
      if (!mounted) return;
      setState(() => _hintIndex = (_hintIndex + 1) % _searchHints.length);
    });
    VoiceSearch.warmUp();
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    // Zomato-style auto-rotating promo banners (users can still swipe freely).
    // The lookback slide gets a long first turn, exactly like the real app.
    _bannerTimer = Timer(const Duration(seconds: 9), () {
      _autoPlayBanner();
      _bannerTimer = Timer.periodic(const Duration(seconds: 5), (_) => _autoPlayBanner());
    });
  }

  void _autoPlayBanner() {
    if (!mounted || !_bannerController.hasClients) return;
    final count = context.read<HomeProvider>().banners.length + 1;
    if (count < 2) return;
    final next = (_bannerIndex + 1) % count;
    _bannerController.animateToPage(
      next,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final location = context.read<LocationProvider>();
    final home = context.read<HomeProvider>();
    await home.load(lat: location.latitude, lng: location.longitude, force: force);
    if (!mounted) return;
    home.loadForYou();
    await context.read<CartProvider>().load(silent: true);
    await context.read<OrderProvider>().loadAll();
    await context.read<NotificationProvider>().refreshUnread();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeProvider>();
    final auth = context.watch<AuthProvider>();
    final location = context.watch<LocationProvider>();
    final activeOrders = context.watch<OrderProvider>().active;
    final banners = home.banners;

    return Scaffold(
      backgroundColor: Colors.white,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _load(force: true),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _hero(context, location, auth, home, banners)),
            if (activeOrders.isNotEmpty)
              SliverToBoxAdapter(child: _liveOrderBanner(context, activeOrders)),
            SliverToBoxAdapter(child: FadeSlideIn(index: 1, child: _categoryRail(context, home))),
            SliverToBoxAdapter(child: FadeSlideIn(index: 2, child: _filterChipRow(context, home))),
            if (home.loading && home.promoted.isEmpty)
              const SliverToBoxAdapter(child: LoadingList(itemCount: 4))
            else if (home.error != null && home.promoted.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 260,
                  child: ErrorView(message: home.error!, onRetry: () => _load(force: true)),
                ),
              )
            else ...[
              if (_dealRestaurants(home).isNotEmpty)
                SliverToBoxAdapter(child: FadeSlideIn(index: 3, child: _dealsGrid(context, home))),
              SliverToBoxAdapter(child: FadeSlideIn(index: 4, child: _exploreMoreTiles(context))),
              SliverToBoxAdapter(child: FadeSlideIn(index: 5, child: _spotlightSection(context, home))),
              SliverToBoxAdapter(child: _allRestaurantsHeader(home)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                sliver: SliverList.builder(
                  itemCount: _dealRestaurants(home).length,
                  itemBuilder: (context, index) {
                    final restaurant = _dealRestaurants(home)[index];
                    return FadeSlideIn(
                      index: index,
                      child: FeaturedRestaurantCard(
                        restaurant: restaurant,
                        dishLabel: _dishLabelFor(home, restaurant),
                        onTap: () => context.push('/restaurant/${restaurant.slug}'),
                        onBookmark: () => AppSnack.show(context, 'Saved to your collections'),
                      ),
                    );
                  },
                ),
              ),
              // room for the floating cart chip + nav bar
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ZomatoCartChip(),
          const ZomatoNavBar(active: 'delivery'),
        ],
      ),
    );
  }

  /// Dark "placed / track" strip Zomato keeps above the categories.
  Widget _liveOrderBanner(BuildContext context, List orders) {
    final order = orders.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: InkWell(
        onTap: () => context.push('/track/${order.id}'),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF2B2B2B), Color(0xFF1A1A1A)]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Text('🛵', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.statusLabel,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('${order.restaurantName} · #${order.orderNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                    color: Colors.white, borderRadius: BorderRadius.circular(6)),
                child: const Text('Track',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1C1C1C))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- hero
  Widget _hero(
    BuildContext context,
    LocationProvider location,
    AuthProvider auth,
    HomeProvider home,
    List<OfferBanner> banners,
  ) {
    final accent = banners.isEmpty
        ? const Color(0xFF1D1240)
        : (_bannerIndex == 0
            ? const Color(0xFF1D1240)
            : _hexColor(banners[(_bannerIndex - 1) % banners.length].backgroundColor));
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent, Color.lerp(accent, Colors.black, 0.42) ?? accent],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 16, color: Colors.white),
                      const SizedBox(width: 3),
                      Flexible(
                        child: InkWell(
                          onTap: () => _pickCity(context),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                location.label ?? 'Home',
                                style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white),
                              ),
                              const Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // GOLD + orders + avatar — pinned to the top right, fixed sizes
                      GestureDetector(
                        onTap: () => context.push('/gold'),
                        child: Container(
                          width: 48,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3D1),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: const [
                              BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
                            ],
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('GOLD',
                                    style: TextStyle(
                                        fontSize: 9.5,
                                        height: 1,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.3,
                                        color: Color(0xFF8A6D1F))),
                                Text('₹1',
                                    style: TextStyle(
                                        fontSize: 9,
                                        height: 1.1,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF8A6D1F))),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => context.push('/wallet'),
                        child: _headerCircle(
                          child: const Icon(Icons.inventory_2_outlined,
                              size: 17, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => context.push('/profile'),
                        child: _headerCircle(
                          color: const Color(0xFFD6E4FA),
                          child: Text(
                            auth.user?.initials ?? 'A',
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2C6BD2)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.only(left: 19, right: 8),
                    child: Text(
                      _addressLine(context, auth, location),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: Colors.white.withValues(alpha: 0.78)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // search + mic + veg mode
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => context.go('/explore'),
                          child: Container(
                            height: 46,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.search, size: 20, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Search "${_searchHints[_hintIndex]}"',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 14.5, color: Colors.grey.shade500),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _startVoiceSearch(context),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.mic_none_rounded,
                              size: 21, color: AppColors.primary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('VEG\nMODE',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 8.5,
                                  height: 1.05,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                  color: Colors.white)),
                          SizedBox(
                            height: 22,
                            child: FittedBox(
                              child: Switch(
                                value: home.vegOnly,
                                activeColor: AppColors.success,
                                inactiveThumbColor: Colors.white,
                                inactiveTrackColor: Colors.white24,
                                onChanged: (value) {
                                  context.read<HomeProvider>().setVegOnly(value);
                                  _load(force: true);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // full-bleed auto-sliding banner
            SizedBox(
              height: 268,
              child: PageView.builder(
                controller: _bannerController,
                onPageChanged: (index) => setState(() => _bannerIndex = index),
                itemCount: banners.length + 1,
                itemBuilder: (context, index) => index == 0
                    ? _lookbackSlide(context)
                    : _bannerSlide(banners[index - 1], index - 1),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                banners.length + 1,
                (dot) {
                  final active = dot == (_bannerIndex % (banners.length + 1));
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 7,
                    width: active ? 7 : 7,
                    decoration: BoxDecoration(
                      color: active ? Colors.white : Colors.white.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }


  // ------------------------------------------------- Zomato hero slide 1
  /// The illustrated "2026 lookback" banner Zomato opens with — dark navy
  /// sky, gold starburst, sticker food, and the cream "Let's go" button.
  Widget _lookbackSlide(BuildContext context) {
    return GestureDetector(
      onTap: () => context.go('/explore'),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF201345), Color(0xFF140C2C)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            // faint stars
            Positioned.fill(
              child: CustomPaint(painter: _StarFieldPainter()),
            ),
            // sticker food around the badge
            const Positioned(left: 18, top: 34, child: _Sticker('🍦', 44, -0.25)),
            const Positioned(left: 44, bottom: 40, child: _Sticker('🍕', 52, 0.18)),
            const Positioned(right: 22, top: 36, child: _Sticker('🍔', 48, 0.22)),
            const Positioned(right: 30, bottom: 26, child: _Sticker('🌮', 52, -0.16)),
            Positioned(
              left: 0,
              right: 0,
              top: 26,
              child: Column(
                children: [
                  SizedBox(
                    height: 132,
                    width: 200,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(200, 132),
                          painter: _StarburstPainter(),
                        ),
                        const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '2026',
                              style: TextStyle(
                                fontSize: 46,
                                height: 0.95,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFF3B7D4),
                                shadows: [
                                  Shadow(color: Color(0xFF7A1E4D), offset: Offset(0, 3)),
                                  Shadow(color: Color(0xFF5A1238), offset: Offset(0, 5)),
                                ],
                              ),
                            ),
                            Text(
                              'lookback',
                              style: TextStyle(
                                fontSize: 22,
                                height: 1,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                color: Color(0xFFF6D9E6),
                                shadows: [
                                  Shadow(color: Color(0xFF7A1E4D), offset: Offset(0, 2)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2D9A8),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: const [
                        BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3)),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("Let's go",
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF20140A))),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward, size: 17, color: Color(0xFF20140A)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------- voice search
  Future<void> _startVoiceSearch(BuildContext context) async {
    final spoken = await VoiceSearch.listen(context);
    if (!mounted || spoken == null || spoken.isEmpty) return;
    context.read<HomeProvider>().setQuery(spoken);
    context.go('/explore?q=${Uri.encodeComponent(spoken)}');
  }

  /// Header address: the freshly detected place wins over the saved address,
  /// so switching to "Current location" actually changes the text.
  String _addressLine(BuildContext context, AuthProvider auth, LocationProvider location) {
    if (location.autoDetected) {
      final detected = location.currentAddress;
      if (detected != null && detected.trim().isNotEmpty) return detected;
      return 'Current location · ${location.city}';
    }
    final address = auth.selectedAddress;
    if (address != null && address.line1.isNotEmpty) {
      return '${address.line1}, ${location.city}';
    }
    return 'Set your delivery address';
  }

  Widget _headerCircle({required Widget child, Color? color}) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color ?? Colors.white.withValues(alpha: 0.22),
          shape: BoxShape.circle,
        ),
        child: child,
      );

  Widget _bannerPlaceholder(Color accent) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 0),
        alignment: Alignment.center,
        child: const Text('🎉', style: TextStyle(fontSize: 60)),
      );

  Widget _bannerSlide(OfferBanner banner, int index) {
    final color = _hexColor(banner.backgroundColor);
    final title = banner.title.isEmpty ? 'Offers for you' : banner.title;
    final cta = banner.ctaLabel.isEmpty ? 'Order now' : banner.ctaLabel;
    return GestureDetector(
      onTap: banner.deepLink.isEmpty ? null : () => _openDeepLink(context, banner.deepLink),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (banner.image.isNotEmpty)
            AppImage(url: banner.image, label: title)
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, Color.lerp(color, Colors.black, 0.3) ?? color],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          // colour wash so the artwork melts into the header
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  color.withValues(alpha: 0.25),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.25),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                    shadows: [Shadow(color: Color(0x55000000), blurRadius: 10)],
                  ),
                ),
                if (banner.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    banner.subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 13,
                        fontWeight: FontWeight.w500),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: index.isEven ? const Color(0xFF1C1C1C) : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        cta,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: index.isEven ? Colors.white : const Color(0xFF1C1C1C),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.arrow_circle_right,
                          size: 16,
                          color: index.isEven ? Colors.white : const Color(0xFF1C1C1C)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- categories rail
  Widget _categoryRail(BuildContext context, HomeProvider home) {
    if (home.cuisines.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        itemCount: home.cuisines.length + 2,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          if (index == 0) return _budgetTile(context);
          if (index == 1) {
            final active = home.selectedCuisine == null;
            return GestureDetector(
              onTap: () => context.read<HomeProvider>().setCuisine(null),
              child: SizedBox(
                width: 72,
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFF7F7F7),
                        border: Border.all(
                          color: active ? const Color(0xFFE23744) : const Color(0xFFE4E4E4),
                          width: active ? 2 : 1,
                        ),
                      ),
                      child: const Icon(Icons.grid_view_rounded,
                          size: 24, color: Color(0xFF6B6B6B)),
                    ),
                    const SizedBox(height: 6),
                    Text('All',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w600)),
                    if (active) ...[
                      const SizedBox(height: 3),
                      Container(width: 42, height: 3, color: const Color(0xFFE23744)),
                    ],
                  ],
                ),
              ),
            );
          }
          final cuisine = home.cuisines[index - 2];
          final active = home.selectedCuisine == cuisine.slug;
          return DishCircle(
            title: cuisine.name,
            image: cuisine.image,
            size: 60,
            selected: active,
            onTap: () {
              context.read<HomeProvider>().setCuisine(active ? null : cuisine.slug);
              if (!active) context.go('/explore');
            },
          );
        },
      ),
    );
  }

  /// "Best offers applied" tile — first item of Zomato's category rail.
  Widget _budgetTile(BuildContext context) {
    return GestureDetector(
      onTap: () => context.go('/explore'),
      child: Container(
        width: 84,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [
            BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              color: const Color(0xFFF4EFE6),
              child: const Column(
                children: [
                  Text('BEST OFFERS',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color(0xFFE23744),
                          fontSize: 8,
                          letterSpacing: 0.4,
                          fontWeight: FontWeight.w900)),
                  Text('APPLIED',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color(0xFFE23744),
                          fontSize: 10,
                          height: 1.1,
                          letterSpacing: 0.4,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                color: const Color(0xFF2A6BD2),
                alignment: Alignment.center,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('Explore ›',
                      style: TextStyle(
                          color: Color(0xFF2A6BD2),
                          fontSize: 9,
                          fontWeight: FontWeight.w900)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ filter chips
  Widget _filterChipRow(BuildContext context, HomeProvider home) {
    final activeCount = (home.vegOnly ? 1 : 0) + (home.minRating != null ? 1 : 0);
    Widget chip(String label, {bool selected = false, IconData? icon, IconData? trailing, Color? iconColor, VoidCallback? onTap, VoidCallback? onTrailing}) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? const Color(0xFFE23744) : const Color(0xFFE4E4E4),
              ),
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: iconColor ?? const Color(0xFF1C1C1C)),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? const Color(0xFFE23744) : const Color(0xFF1C1C1C),
                    )),
                if (activeCount > 0 && label.startsWith('Filters')) ...[
                  Text(' ($activeCount)',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE23744))),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: onTrailing,
                    child: Icon(trailing, size: 15, color: const Color(0xFF8A8A8A)),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        children: [
          chip('Filters',
              icon: Icons.tune,
              selected: activeCount > 0,
              trailing: Icons.keyboard_arrow_down,
              onTap: () => showZomatoFilters(context, onApply: () => _load(force: true))),
          chip('Near & Fast',
              icon: Icons.bolt,
              iconColor: AppColors.success,
              selected: home.sort == 'delivery_time',
              onTap: () {
                context.read<HomeProvider>().setSort(
                    home.sort == 'delivery_time' ? 'popular' : 'delivery_time');
                _load(force: true);
              }),
          if (home.vegOnly)
            chip('Pure Veg', selected: true, trailing: Icons.close, onTrailing: () {
              context.read<HomeProvider>().setVegOnly(false);
              _load(force: true);
            }),
          if (home.minRating != null)
            chip('${home.minRating!.toStringAsFixed(1)}+', selected: true, trailing: Icons.close,
                onTrailing: () {
              context.read<HomeProvider>().setMinRating(null);
              _load(force: true);
            }),
          chip('Under ₹250', selected: home.sort == 'price_low', onTap: () {
            context.read<HomeProvider>().setSort(home.sort == 'price_low' ? 'popular' : 'price_low');
            _load(force: true);
          }),
          chip('Schedule', onTap: () {
            AppSnack.show(context, 'Scheduled delivery slots open at checkout.');
          }),
        ],
      ),
    );
  }

  Widget _capsTitle(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontSize: 13,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: Color(0xFF7A7A7A),
          ),
        ),
      );

  // --------------------------------------------------------- featured card
  Widget _featuredCard(BuildContext context, Restaurant restaurant) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Featured',
                style: TextStyle(fontSize: 13, color: Color(0xFF8A8A8A))),
          ),
          GestureDetector(
            onTap: () => context.push('/restaurant/${restaurant.slug}'),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  SizedBox(
                    height: 190,
                    width: double.infinity,
                    child: AppImage(url: restaurant.image, label: restaurant.name),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        restaurant.offerText ?? '${restaurant.cuisineLabel} · ₹${restaurant.priceForTwo.toInt()}',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Icon(Icons.bookmark_border, size: 22, color: Colors.white.withValues(alpha: 0.9)),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    right: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F8A46),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.star, size: 10, color: Colors.white),
                                  const SizedBox(width: 2),
                                  Text(restaurant.rating.toStringAsFixed(1),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              restaurant.deliveryTimeLabel,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  shadows: [Shadow(color: Color(0x88000000), blurRadius: 4)]),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          restaurant.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                        ),
                        Text(
                          '${restaurant.cuisineLabel} · ${Formatters.km(restaurant.distanceKm)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Restaurant> _dealRestaurants(HomeProvider home) {
    final all = <Restaurant>[
      ...home.promoted,
      ...home.topRated,
      ...home.fastDelivery,
      ...home.pureVeg,
    ];
    final seen = <String>{};
    final out = <Restaurant>[];
    for (final r in all) {
      if (seen.add(r.slug)) out.add(r);
    }
    return out;
  }

  // ------------------------------------------------------------ deals grid
  Widget _dealsGrid(BuildContext context, HomeProvider home) {
    final items = _dealRestaurants(home).take(9).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _capsTitle('Recommended with deals'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 16,
              childAspectRatio: 0.68,
            ),
            itemBuilder: (context, index) => _gridCard(context, items[index], index),
          ),
        ),
      ],
    );
  }

  Widget _gridCard(BuildContext context, Restaurant restaurant, [int index = 0]) {
    final match = RegExp(r'\d+').firstMatch(restaurant.deliveryTimeLabel);
    final fastest = match == null ? 99 : int.tryParse(match.group(0)!) ?? 99;
    final fast = fastest <= 30;
    return FadeSlideIn(
      index: index,
      child: PressScale(
        onTap: () => context.push('/restaurant/${restaurant.slug}'),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1.39,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AppImage(url: restaurant.image, label: restaurant.name),
                    ),
                    if (restaurant.offerText != null)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xE61A1A1A),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            restaurant.offerText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -9),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F7A4C),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 10, color: Colors.white),
                        const SizedBox(width: 2),
                        Text(
                          restaurant.rating <= 0 ? 'New' : restaurant.rating.toStringAsFixed(1),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    restaurant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(fast ? Icons.bolt : Icons.schedule,
                          size: 11, color: const Color(0xFF1F7A4C)),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          fast ? 'NEAR & FAST' : 'STANDARD DELIVERY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 9.5,
                              letterSpacing: 0.2,
                              color: Color(0xFF1F7A4C),
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 11, color: Color(0xFF1F7A4C)),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          restaurant.deliveryTimeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF1F7A4C),
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Chicken curry • ₹182" — the dish chip Zomato overlays on feed cards.
  String? _dishLabelFor(HomeProvider home, Restaurant restaurant) {
    for (final dish in home.budgetItems) {
      if (dish.restaurantSlug == restaurant.slug) {
        return '${dish.name} • ₹${dish.price.toInt()}';
      }
    }
    final cuisine = restaurant.cuisines.isEmpty ? '' : restaurant.cuisines.first;
    if (cuisine.isEmpty || restaurant.priceForTwo <= 0) return null;
    return '$cuisine • ₹${restaurant.priceForTwo.toInt()}';
  }

  Widget _allRestaurantsHeader(HomeProvider home) {
    final count = _dealRestaurants(home).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count RESTAURANTS DELIVERING TO YOU',
            style: const TextStyle(
              fontSize: 12,
              letterSpacing: 0.6,
              fontWeight: FontWeight.w700,
              color: Color(0xFF7A7A7A),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Featured',
              style: TextStyle(fontSize: 13, color: Color(0xFF8A8A8A))),
        ],
      ),
    );
  }

  /// "In the spotlight" — Zomato's wide promo carousel.
  Widget _spotlightSection(BuildContext context, HomeProvider home) {
    final banners = home.banners;
    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _capsTitle('In the spotlight'),
        SizedBox(
          height: 236,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: banners.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final banner = banners[index];
              return PressScale(
                onTap: () {
                  if (banner.deepLink.startsWith('/')) {
                    context.push(banner.deepLink);
                  } else {
                    context.go('/explore');
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 300,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          height: 168,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: AppImage(
                                  url: banner.image,
                                  label: banner.title,
                                  fallbackColor: _hexColor(banner.backgroundColor),
                                ),
                              ),
                              if (banner.subtitle.isNotEmpty)
                                Positioned(
                                  left: 10,
                                  top: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xE61A1A1A),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      banner.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 8,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(5, (dot) {
                                    return Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 2),
                                      decoration: BoxDecoration(
                                        color: dot == 0
                                            ? Colors.white
                                            : Colors.white.withValues(alpha: 0.55),
                                        shape: BoxShape.circle,
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              banner.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.star, size: 10, color: Colors.white),
                                SizedBox(width: 3),
                                Text('4.5',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.schedule, size: 13, color: Color(0xFF4A4A4A)),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              banner.ctaLabel.isEmpty
                                  ? '25-30 mins | 1.5 km'
                                  : banner.ctaLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFF3D3D3D)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------- explore more
  Widget _exploreMoreTiles(BuildContext context) {
    final tiles = <(IconData, String, Color, String)>[
      (Icons.percent, 'Offers', const Color(0xFF2A6BD2), '/explore'),
      (Icons.star_rounded, 'Top 10', const Color(0xFFF2B01E), '/explore'),
      (Icons.train_rounded, 'Food on\ntrain', const Color(0xFF2A6BD2), '/explore'),
      (Icons.card_giftcard_rounded, 'Collections', const Color(0xFFE23744), '/explore'),
      (Icons.redeem_rounded, 'Gift cards', const Color(0xFFD6336C), '/gold'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _capsTitle('Explore more'),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: tiles.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final tile = tiles[index];
              return PressScale(
                onTap: () => context.push(tile.$4),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 104,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFEFEFEF)),
                    boxShadow: const [
                      BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: tile.$3.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(tile.$1, size: 24, color: tile.$3),
                      ),
                      Text(
                        tile.$2,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _openDeepLink(BuildContext context, String link) {
    if (link.startsWith('/')) {
      context.push(link);
    }
  }

  Widget _dineoutStrip(BuildContext context, HomeProvider home) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: home.dineoutTitle,
          subtitle: 'Reserve a table in seconds',
          actionLabel: 'See all',
          onAction: () => context.push('/dineout'),
        ),
        SizedBox(
          height: 152,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: home.dineoutVenues.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final venue = home.dineoutVenues[index];
              return InkWell(
                onTap: () => context.push('/dineout'),
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 200,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          AppImage(
                            url: venue.image,
                            width: 200,
                            height: 106,
                            borderRadius: 12,
                            label: venue.name,
                          ),
                          Positioned(
                            bottom: 6,
                            left: 6,
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('Flat 20% off',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(venue.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text('${venue.rating}★ · ${venue.locality}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10.5, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Duplicate of the "What's on your mind?" rail — hidden so the circle rail
  /// appears exactly once, like Zomato's home.
  Widget _mindStrip(BuildContext context, HomeProvider home) => const SizedBox.shrink();

  Widget _horizontalSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required List restaurants,
  }) {
    if (restaurants.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, subtitle: subtitle),
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: restaurants.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final restaurant = restaurants[index];
              return RestaurantTile(
                restaurant: restaurant,
                onTap: () => context.push('/restaurant/${restaurant.slug}'),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _couponStrip(BuildContext context, List<Coupon> coupons) {
    if (coupons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Offers for you',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: coupons.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final coupon = coupons[index];
                final color = _hexColor(coupon.bannerColor);
                return Container(
                  width: 170,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        coupon.headline.isEmpty ? coupon.title : coupon.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Expanded(
                        child: Text(
                          coupon.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              coupon.code,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const Icon(Icons.content_copy, size: 12, color: AppColors.textTertiary),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _hexColor(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = int.tryParse(cleaned, radix: 16) ?? 0xE23744;
    return Color(0xFF000000 | value);
  }

  /// "Select a location" sheet — Zomato's layout: search, current location,
  /// add address, rain note, saved + recent locations, then the city list.
  void _pickCity(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF7F7F7),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        final search = TextEditingController();
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final location = sheetContext.watch<LocationProvider>();
            final auth = sheetContext.watch<AuthProvider>();
            final query = search.text.trim().toLowerCase();
            final cities = LocationProvider.cities
                .where((c) =>
                    query.isEmpty ||
                    '${c['name']}'.toLowerCase().contains(query) ||
                    '${c['state']}'.toLowerCase().contains(query))
                .toList();
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.92,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD7D7D7),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 16, 6),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.keyboard_arrow_down, size: 24),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                          const Text('Select a location',
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: TextField(
                          controller: search,
                          onChanged: (_) => setSheetState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Search for area, street name…',
                            hintStyle: TextStyle(fontSize: 13),
                            prefixIcon: Icon(Icons.search, size: 20, color: AppColors.primary),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          _sheetCard([
                            _actionRow(
                              icon: Icons.my_location,
                              iconColor: AppColors.primary,
                              title: location.detecting
                                  ? 'Detecting your location…'
                                  : 'Use current location',
                              subtitle: location.locationError ??
                                  '${location.label ?? 'Your GPS'} · ${location.city}',
                              busy: location.detecting,
                              onTap: location.detecting
                                  ? null
                                  : () async {
                                      final ok = await sheetContext
                                          .read<LocationProvider>()
                                          .locateAndSelect();
                                      if (!sheetContext.mounted) return;
                                      if (ok) {
                                        Navigator.pop(sheetContext);
                                        _load(force: true);
                                      } else {
                                        setSheetState(() {});
                                      }
                                    },
                            ),
                            _actionRow(
                              icon: Icons.add,
                              iconColor: AppColors.primary,
                              title: 'Add Address',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                context.push('/addresses');
                              },
                            ),
                            _actionRow(
                              icon: Icons.file_download_outlined,
                              iconColor: AppColors.primary,
                              title: 'Import addresses from Blinkit',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                context.push('/addresses');
                              },
                            ),
                          ]),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE4EEFC),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              children: [
                                Text('🌧️', style: TextStyle(fontSize: 18)),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'During rains, delivery partners may take longer to reach you',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.35,
                                        color: Color(0xFF1B3B63),
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (auth.addresses.isNotEmpty) ...[
                            _sectionLabel('SAVED ADDRESSES'),
                            _sheetCard([
                              for (final address in auth.addresses)
                                _savedAddressRow(sheetContext, address, setSheetState),
                            ]),
                          ],
                          _sectionLabel('CITIES WE DELIVER TO'),
                          _sheetCard([
                            for (final city in cities)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.location_city, size: 19),
                                title: Text(city['name'] as String,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: location.city == city['name']
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    )),
                                subtitle: Text(city['state'] as String,
                                    style: const TextStyle(fontSize: 11)),
                                trailing: location.city == city['name']
                                    ? const Icon(Icons.check_circle,
                                        size: 18, color: AppColors.primary)
                                    : const Icon(Icons.chevron_right,
                                        size: 18, color: AppColors.textSecondary),
                                onTap: () async {
                                  await sheetContext
                                      .read<LocationProvider>()
                                      .selectCity(city);
                                  if (!sheetContext.mounted) return;
                                  Navigator.pop(sheetContext);
                                  _load(force: true);
                                },
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 10.5,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
            color: AppColors.textTertiary,
          ),
        ),
      );

  Widget _sheetCard(List<Widget> children) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );

  Widget _actionRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    bool busy = false,
    VoidCallback? onTap,
  }) {
    return ListTile(
      dense: true,
      leading: busy
          ? const SizedBox(
              width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(icon, size: 20, color: iconColor),
      title: Text(title,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: iconColor == AppColors.primary ? AppColors.primary : AppColors.textPrimary)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 11.5)),
      trailing: const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
      onTap: onTap,
    );
  }

  Widget _savedAddressRow(
      BuildContext sheetContext, AddressModel address, StateSetter setSheetState) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🌧️', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(address.label,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            border: Border.all(color: const Color(0xFF8FC7A6)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('Selected',
                              style: TextStyle(fontSize: 9.5, color: Color(0xFF2E7D4F))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      address.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _circleAction(Icons.more_horiz, () {
                Navigator.pop(sheetContext);
                sheetContext.push('/addresses');
              }),
              const SizedBox(width: 8),
              _circleAction(Icons.turn_right, () {
                Navigator.pop(sheetContext);
                AppSnack.show(sheetContext, 'Directions opened for ${address.label}');
              }),
              const SizedBox(width: 8),
              _circleAction(Icons.camera_alt_outlined, () {
                AppSnack.show(sheetContext, 'Add a photo of your door for faster delivery');
              }),
              const SizedBox(width: 8),
              _circleAction(Icons.push_pin_outlined, () {
                AppSnack.show(sheetContext, 'Pinned ${address.label} as your default spot');
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _circleAction(IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFE6E6E6)),
          ),
          child: Icon(icon, size: 16, color: AppColors.primary),
        ),
      );
}

/// Tiny helper reused by other screens for hex colours from the API.
Color hexToColor(String hex) {
  final cleaned = hex.replaceAll('#', '');
  final value = int.tryParse(cleaned, radix: 16) ?? 0xE23744;
  return Color(0xFF000000 | value);
}

class _Sticker extends StatelessWidget {
  const _Sticker(this.emoji, this.size, this.rotation);

  final String emoji;
  final double size;
  final double rotation;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotation,
      child: Text(emoji, style: TextStyle(fontSize: size)),
    );
  }
}

class _StarFieldPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.7);
    const stars = [
      Offset(0.08, 0.18), Offset(0.16, 0.62), Offset(0.30, 0.10),
      Offset(0.62, 0.14), Offset(0.78, 0.55), Offset(0.90, 0.30),
      Offset(0.46, 0.82), Offset(0.70, 0.86), Offset(0.22, 0.88),
    ];
    for (final star in stars) {
      canvas.drawCircle(
        Offset(star.dx * size.width, star.dy * size.height),
        star.dx > 0.5 ? 1.6 : 1.2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StarburstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outer = size.height * 0.95;
    final inner = size.height * 0.44;
    final path = Path();
    const points = 12;
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = (i * 3.14159265 / points) - 1.5708;
      final point = Offset(
        center.dx + radius * 1.15 * _cos(angle),
        center.dy + radius * _sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFE9C46A));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFB98B2E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  double _cos(double a) => math.cos(a);
  double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
