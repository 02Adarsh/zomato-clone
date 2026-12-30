import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/cart_bar.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/rating_badge.dart';
import '../../core/widgets/veg_badge.dart';
import '../../data/models/catalog.dart';
import '../../data/models/social.dart';
import '../../data/repositories/restaurant_repository.dart';
import '../../state/cart_provider.dart';
import '../../state/location_provider.dart';

class RestaurantScreen extends StatefulWidget {
  const RestaurantScreen({super.key, required this.slug});

  final String slug;

  @override
  State<RestaurantScreen> createState() => _RestaurantScreenState();
}

class _RestaurantScreenState extends State<RestaurantScreen> {
  final _repo = RestaurantRepository();
  final _scrollController = ScrollController();

  Restaurant? _restaurant;
  List<Review> _reviews = [];
  RatingSummary? _summary;
  bool _loading = true;
  String? _error;
  bool _vegOnly = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final location = context.read<LocationProvider>();
      final restaurant = await _repo.detail(widget.slug,
          lat: location.latitude, lng: location.longitude);
      // reviews are keyed by restaurant id; a failure here must not blank the menu
      var reviews = <Review>[];
      var summary = const RatingSummary();
      try {
        reviews = await _repo.reviews(restaurant.id);
        summary = await _repo.ratingSummary(restaurant.id);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _restaurant = restaurant;
        _reviews = reviews;
        _summary = summary;
        _loading = false;
      });
      await context.read<CartProvider>().load(silent: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (_error != null || _restaurant == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ErrorView(message: _error ?? 'Restaurant not found', onRetry: _load),
      );
    }

    final restaurant = _restaurant!;
    final categories = restaurant.menu
        .map((category) => MenuCategory(
              id: category.id,
              name: category.name,
              items: _vegOnly
                  ? category.items.where((item) => item.isVeg).toList()
                  : category.items,
            ))
        .where((category) => category.items.isNotEmpty)
        .toList();

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 210,
            backgroundColor: Colors.white,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: Colors.white,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back, size: 20, color: AppColors.textPrimary),
                  onPressed: () => context.pop(),
                ),
              ),
            ),
            actions: [
              GestureDetector(
                onTap: () => context.go('/explore'),
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFEDEDED)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search, size: 16, color: AppColors.textPrimary),
                      SizedBox(width: 5),
                      Text('Search',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFDE7E9), Color(0xFFF9DFC9)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.wifi_tethering, size: 13, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text('HOST\nMODE',
                        style: TextStyle(
                            fontSize: 8,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF8A4B2A))),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFEDEDED)),
                  ),
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.more_vert, size: 18),
                    onSelected: (value) {
                      if (value == 'favorite') _toggleFavorite();
                      if (value == 'share') {
                        AppSnack.show(context, 'Restaurant link copied');
                      }
                      if (value == 'details') {
                        AppSnack.show(context, '${restaurant.name} · ${restaurant.cuisineLabel}');
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'favorite',
                        child: Row(
                          children: [
                            Icon(
                              restaurant.isFavorite ? Icons.favorite : Icons.favorite_border,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(restaurant.isFavorite ? 'Remove favourite' : 'Add to favourites',
                                style: const TextStyle(fontSize: 13.5)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share_outlined, size: 18),
                            SizedBox(width: 10),
                            Text('Share restaurant', style: TextStyle(fontSize: 13.5)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'details',
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 18),
                            SizedBox(width: 10),
                            Text('Restaurant info', style: TextStyle(fontSize: 13.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(url: restaurant.image, label: restaurant.name),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Color(0xCC000000)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(child: _header(restaurant)),
          SliverToBoxAdapter(child: _tabs()),
          ..._tabBody(categories, restaurant),
          const SliverToBoxAdapter(child: SizedBox(height: 30)),
        ],
      ),
      bottomNavigationBar: CartBar(onTap: () => context.push('/cart')),
    );
  }

  List<Widget> _menuSlivers(List<MenuCategory> categories, Restaurant restaurant) {
    if (categories.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: EmptyState(
            emoji: '🥗',
            title: 'No veg items here',
            message: 'Turn off the veg filter to see the full menu.',
          ),
        ),
      ];
    }
    final slivers = <Widget>[
      SliverToBoxAdapter(child: _dietChips(restaurant)),
      SliverToBoxAdapter(child: _recommendedRow()),
    ];
    for (final category in categories) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            child: Row(
              children: [
                Text(category.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Text('${category.items.length}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textTertiary)),
              ],
            ),
          ),
        ),
      );
      slivers.add(
        SliverList.separated(
          itemCount: category.items.length,
          separatorBuilder: (_, __) => const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1),
          ),
          itemBuilder: (context, index) => _menuItemTile(category.items[index], restaurant),
        ),
      );
    }
    return slivers;
  }

  /// Zomato's Filters / Veg / Egg / Non-veg chip row.
  Widget _dietChips(Restaurant restaurant) {
    final items = restaurant.menu.expand((c) => c.items).toList();
    final hasEgg = items.any((i) => !i.isVeg);
    Widget chip(String label, IconData? icon, bool selected, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE9F7EF) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.success : const Color(0xFFE4E4E4),
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: selected ? AppColors.success : AppColors.textSecondary),
                const SizedBox(width: 5),
              ],
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? AppColors.success : AppColors.textPrimary)),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        children: [
          chip('Filters', Icons.tune, false, () => _showMenuFilters(restaurant)),
          chip('Veg', Icons.stop_circle_outlined, _vegOnly, () async {
            setState(() => _vegOnly = !_vegOnly);
            await _load();
          }),
          if (hasEgg)
            chip('Non-veg', Icons.circle_outlined, false, () {
              setState(() => _vegOnly = false);
              AppSnack.show(context, 'Showing all dishes');
            }),
          chip('Bestsellers', Icons.local_fire_department_outlined, false, () {
            AppSnack.show(context, 'Bestsellers are marked with a ⭐ in the menu');
          }),
        ],
      ),
    );
  }

  void _showMenuFilters(Restaurant restaurant) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Filter the menu',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            SwitchListTile(
              value: _vegOnly,
              activeColor: AppColors.success,
              title: const Text('Veg only', style: TextStyle(fontSize: 13.5)),
              onChanged: (value) async {
                setState(() => _vegOnly = value);
                Navigator.pop(sheetContext);
                await _load();
              },
            ),
            ListTile(
              leading: const Icon(Icons.local_fire_department_outlined, size: 20),
              title: const Text('Bestsellers only', style: TextStyle(fontSize: 13.5)),
              onTap: () {
                Navigator.pop(sheetContext);
                AppSnack.show(context, 'Bestsellers are marked with a ⭐ in the menu');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _recommendedRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          const Spacer(),
          InkWell(
            onTap: () async {
              setState(() => _vegOnly = !_vegOnly);
              await _load();
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _vegOnly ? const Color(0xFFE9F7EF) : Colors.white,
                border: Border.all(
                    color: _vegOnly ? AppColors.success : AppColors.divider),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.success, width: 1.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Center(
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                            color: AppColors.success, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('Veg only',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _vegOnly ? AppColors.success : AppColors.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(Restaurant restaurant) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  restaurant.name,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w900, height: 1.15),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F8A70),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.star, size: 11, color: Colors.white),
                        const SizedBox(width: 2),
                        Text(restaurant.rating.toStringAsFixed(1),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${Formatters.compact(restaurant.ratingCount)} orders',
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textTertiary,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dotted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${restaurant.distanceKm != null ? '${Formatters.km(restaurant.distanceKm)} · ' : ''}'
                  '${restaurant.locality}, ${restaurant.city}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.bolt, size: 15, color: Color(0xFF1F8A70)),
              const SizedBox(width: 2),
              Text(restaurant.deliveryTimeLabel,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1F8A70))),
              const SizedBox(width: 6),
              const Text('·',
                  style: TextStyle(fontSize: 13, color: AppColors.textTertiary)),
              const SizedBox(width: 6),
              const Text('Schedule for later',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              const Icon(Icons.keyboard_arrow_down, size: 16, color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 12),
          // trust chips
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _trustChip('No packaging charges'),
                _trustChip('Last 100 orders without complaints'),
                _trustChip('${Formatters.compact(restaurant.ratingCount)} ratings'),
              ],
            ),
          ),
          if (restaurant.offerText != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFEDEDED)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Text('🎟️', style: TextStyle(fontSize: 15)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      restaurant.offerText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Text('3 offers',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  const Icon(Icons.keyboard_arrow_down, size: 16),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _trustChip(String text) => Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.check, size: 13, color: Color(0xFF1F8A70)),
            const SizedBox(width: 5),
            Text(text, style: const TextStyle(fontSize: 11.5)),
          ],
        ),
      );

  Widget _infoChip(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: AppColors.textPrimary),
              const SizedBox(width: 3),
              Text(value,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 9.5, color: AppColors.textTertiary)),
        ],
      ),
    );
  }

  static const _tabLabels = ['Order online', 'Dineout', 'Reviews', 'Menu', 'Photos'];

  Widget _tabs() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [for (var i = 0; i < _tabLabels.length; i++) _tabButton(i)],
        ),
      ),
    );
  }

  Widget _tabButton(int index) {
    final selected = _tab == index;
    final label = index == 2
        ? 'Reviews${_reviews.isEmpty ? '' : ' (${_reviews.length})'}'
        : _tabLabels[index];
    return InkWell(
      onTap: () => setState(() => _tab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  List<Widget> _tabBody(List<MenuCategory> categories, Restaurant restaurant) {
    switch (_tab) {
      case 0:
        return _menuSlivers(categories, restaurant);
      case 1:
        return [SliverToBoxAdapter(child: _dineoutTab(restaurant))];
      case 2:
        return [SliverToBoxAdapter(child: _reviewsSection())];
      case 3:
        return [SliverToBoxAdapter(child: _fullMenuTab(categories))];
      default:
        return [SliverToBoxAdapter(child: _photosTab(restaurant, categories))];
    }
  }

  /// Zomato's "Dineout" tab.
  Widget _dineoutTab(Restaurant restaurant) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Dineout at this restaurant',
                    style: TextStyle(
                        color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  restaurant.priceForTwo > 0
                      ? '\u20b9${restaurant.priceForTwo.toStringAsFixed(0)} for two \u00b7 '
                          '${restaurant.timingLabel.isEmpty ? 'Open now' : restaurant.timingLabel}'
                      : 'Table booking available',
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.push('/dineout'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('Book a table',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text('Why dine here',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          _dineoutRow(Icons.local_offer_outlined, 'Pre-book and get 15% off the bill'),
          _dineoutRow(Icons.event_seat_outlined, 'Instant table confirmation'),
          _dineoutRow(Icons.card_giftcard_outlined, 'Loyalty points on every visit'),
          _dineoutRow(Icons.qr_code_2_outlined, 'Scan and pay at the table'),
          if (restaurant.vegType == 'veg')
            _dineoutRow(Icons.eco_outlined, 'Pure vegetarian kitchen'),
        ],
      ),
    );
  }

  Widget _dineoutRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.35)),
          ),
        ],
      ),
    );
  }

  /// Zomato's "Menu" tab - the full menu card, no ADD buttons.
  Widget _fullMenuTab(List<MenuCategory> categories) {
    if (categories.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 30, 16, 0),
        child: EmptyState(
          emoji: '\ud83d\udcd6',
          title: 'Menu not available',
          message: 'This restaurant has not published a menu card yet.',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final category in categories) ...[
            Text(category.name,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            for (final item in category.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: VegBadge(isVeg: item.isVeg),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                          if ((item.description ?? '').isNotEmpty)
                            Text(item.description!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10.5, color: AppColors.textTertiary)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(Formatters.money(item.price),
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            const Divider(height: 20),
          ],
        ],
      ),
    );
  }

  /// Zomato's "Photos" tab - cover plus every dish shot.
  Widget _photosTab(Restaurant restaurant, List<MenuCategory> categories) {
    final photos = <String>[
      if (restaurant.image.isNotEmpty) restaurant.image,
      ...restaurant.gallery,
      for (final category in categories)
        for (final item in category.items)
          if (item.image.isNotEmpty) item.image,
    ];
    if (photos.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 30, 16, 0),
        child: EmptyState(
          emoji: '\ud83d\udcf7',
          title: 'No photos yet',
          message: 'Photos of this place will show up here.',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('${photos.length} photos',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
            children: [
              for (final url in photos)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AppImage(url: url, label: restaurant.name),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _menuItemTile(MenuItem item, Restaurant restaurant) {
    final quantity = context.watch<CartProvider>().quantityFor(item.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.isBestseller)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Pill(label: '★ BESTSELLER', color: AppColors.gold),
                  ),
                Row(
                  children: [
                    VegBadge(isVeg: item.isVeg),
                    const SizedBox(width: 6),
                    if (item.isRecommended)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.thumb_up_alt, size: 11, color: AppColors.success),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(item.name,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(Formatters.money(item.price),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    if (item.mrp != null && item.mrp! > item.price) ...[
                      const SizedBox(width: 6),
                      Text(
                        Formatters.money(item.mrp!),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textTertiary,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.35),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (item.calories != null)
                      Text('${item.calories} kcal · ',
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textTertiary)),
                    if (item.serves.isNotEmpty)
                      Text(item.serves,
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textTertiary)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AppImage(url: item.image, width: 108, height: 100, borderRadius: 10, label: item.name),
                  Positioned(
                    bottom: -13,
                    left: 6,
                    right: 6,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: quantity > 0
                        ? QuantityStepper(
                            key: ValueKey('qty-$quantity'),
                            quantity: quantity,
                            compact: true,
                            onIncrement: () => _addToCart(item, restaurant),
                            onDecrement: () => context
                                .read<CartProvider>()
                                .decrementByItem(item.id),
                          )
                        : SizedBox(
                            key: const ValueKey('add'),
                            height: 30,
                            child: ElevatedButton(
                              onPressed: () => _addToCart(item, restaurant),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(color: AppColors.divider),
                                elevation: 2,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                                textStyle: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                              child: Text(item.hasCustomisation ? 'ADD +' : 'ADD'),
                            ),
                          ),
                    ),
                  ),
                  if (!item.isAvailable)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: Text('Sold out',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (item.hasCustomisation)
                TextButton(
                  onPressed: () => _openCustomisation(item, restaurant),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Customise',
                      style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reviewsSection() {
    final summary = _summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(summary.average.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                    Text('${summary.count} ratings',
                        style: const TextStyle(fontSize: 11, color: AppColors.textTertiary)),
                  ],
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    children: [
                      for (var star = 5; star >= 1; star--)
                        Row(
                          children: [
                            Text('$star', style: const TextStyle(fontSize: 10)),
                            const SizedBox(width: 4),
                            const Icon(Icons.star, size: 10, color: AppColors.gold),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: summary.count == 0
                                      ? 0
                                      : (summary.histogram[star] ?? 0) / summary.count,
                                  minHeight: 5,
                                  backgroundColor: AppColors.divider,
                                  valueColor: const AlwaysStoppedAnimation(AppColors.gold),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 26,
                              child: Text(
                                '${summary.histogram[star] ?? 0}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 10, color: AppColors.textTertiary),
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
        if (_reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: EmptyState(
              emoji: '💬',
              title: 'No reviews yet',
              message: 'Be the first to share your experience.',
            ),
          )
        else
          ..._reviews.map(
            (review) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                        child: Text(
                          review.userName.isEmpty ? 'Z' : review.userName[0],
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(review.userName,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      RatingBadge(rating: review.rating.toDouble(), compact: true),
                      const Spacer(),
                      Text(review.createdLabel,
                          style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                    ],
                  ),
                  if (review.comment.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(review.comment,
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textSecondary, height: 1.4)),
                  ],
                  if (review.ownerResponse.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('Response: ${review.ownerResponse}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                    ),
                  ],
                  if (review.helpfulCount > 0) ...[
                    const SizedBox(height: 6),
                    Text('${review.helpfulCount} found this helpful',
                        style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _addToCart(MenuItem item, Restaurant restaurant) async {
    if (!restaurant.isOpen) {
      AppSnack.show(context, 'This restaurant is currently closed.', error: true);
      return;
    }
    final cart = context.read<CartProvider>();
    final ok = await cart.addItem(menuItemId: item.id);
    if (!mounted || ok) return;
    if (cart.error != null) {
      AppSnack.show(context, cart.error!, error: true);
      return;
    }
    // cart conflict → ask to replace
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace cart items?'),
        content: Text(
          'Your cart has items from ${cart.restaurantName ?? 'another restaurant'}. '
          'Do you want to discard them and add ${item.name} from ${restaurant.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep cart'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (replace == true && mounted) {
      final added = await cart.addItem(menuItemId: item.id, replace: true);
      if (!mounted) return;
      if (added) {
        AppSnack.show(context, '${item.name} added to cart');
      } else {
        AppSnack.show(context, cart.error ?? 'Could not add item', error: true);
      }
    }
  }

  Future<void> _openCustomisation(MenuItem item, Restaurant restaurant) async {
    final result = await showModalBottomSheet<_Customisation>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CustomisationSheet(item: item),
    );
    if (result == null || !mounted) return;
    final cart = context.read<CartProvider>();
    final ok = await cart.addItem(
      menuItemId: item.id,
      quantity: result.quantity,
      variantId: result.variantId,
      addonIds: result.addonIds,
      notes: result.notes,
    );
    if (!mounted) return;
    if (ok) {
      AppSnack.show(context, '${item.name} added to cart');
    } else if (cart.error != null) {
      AppSnack.show(context, cart.error!, error: true);
    }
  }

  Future<void> _toggleFavorite() async {
    try {
      final favorited = await _repo.toggleFavorite(widget.slug);
      if (!mounted) return;
      setState(() => _restaurant = _restaurant!.copyWith(isFavorite: favorited));
      AppSnack.show(context, favorited ? 'Added to favourites' : 'Removed from favourites');
    } catch (_) {}
  }
}

class _Customisation {
  const _Customisation({
    required this.quantity,
    this.variantId,
    this.addonIds = const [],
    this.notes = '',
  });

  final int quantity;
  final int? variantId;
  final List<int> addonIds;
  final String notes;
}

class _CustomisationSheet extends StatefulWidget {
  const _CustomisationSheet({required this.item});

  final MenuItem item;

  @override
  State<_CustomisationSheet> createState() => _CustomisationSheetState();
}

class _CustomisationSheetState extends State<_CustomisationSheet> {
  ItemVariant? _selectedVariant;
  final Set<int> _selectedAddons = {};
  final _notesController = TextEditingController();
  int _quantity = 1;

  @override
  void initState() {
    super.initState();
    if (widget.item.variants.isNotEmpty) {
      _selectedVariant = widget.item.variants.firstWhere(
        (v) => v.isDefault,
        orElse: () => widget.item.variants.first,
      );
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  double get _unitPrice {
    final base = _selectedVariant?.price ?? widget.item.price;
    final addons = widget.item.addons
        .where((a) => _selectedAddons.contains(a.id))
        .fold<double>(0, (sum, a) => sum + a.price);
    return base + addons;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [VegBadge(isVeg: item.isVeg), const SizedBox(width: 6)]),
                        const SizedBox(height: 6),
                        Text(item.name,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(Formatters.money(item.price),
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.variants.isNotEmpty) ...[
                      const Text('Choose a portion',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      ...item.variants.map(
                        (variant) => RadioListTile<ItemVariant>(
                          value: variant,
                          // ignore: deprecated_member_use
                          groupValue: _selectedVariant,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          activeColor: AppColors.primary,
                          title: Text(variant.name, style: const TextStyle(fontSize: 13.5)),
                          secondary: Text(Formatters.money(variant.price),
                              style: const TextStyle(fontSize: 13)),
                          // ignore: deprecated_member_use
                          onChanged: (value) => setState(() => _selectedVariant = value),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (item.addons.isNotEmpty) ...[
                      const Text('Add extras',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      ...item.addons.map(
                        (addon) => CheckboxListTile(
                          value: _selectedAddons.contains(addon.id),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          activeColor: AppColors.primary,
                          controlAffinity: ListTileControlAffinity.trailing,
                          title: Row(
                            children: [
                              VegBadge(isVeg: addon.isVeg, size: 11),
                              const SizedBox(width: 6),
                              Text(addon.name, style: const TextStyle(fontSize: 13.5)),
                            ],
                          ),
                          subtitle: Text(Formatters.money(addon.price),
                              style: const TextStyle(fontSize: 11.5)),
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _selectedAddons.add(addon.id);
                            } else {
                              _selectedAddons.remove(addon.id);
                            }
                          }),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _notesController,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        hintText: 'Any special instructions? (optional)',
                        counterText: '',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: Row(
                children: [
                  QuantityStepper(
                    quantity: _quantity,
                    onIncrement: () => setState(() => _quantity++),
                    onDecrement: () =>
                        setState(() => _quantity = _quantity > 1 ? _quantity - 1 : 1),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      label: 'Add · ${Formatters.money(_unitPrice * _quantity)}',
                      onPressed: () => Navigator.pop(
                        context,
                        _Customisation(
                          quantity: _quantity,
                          variantId: _selectedVariant?.id,
                          addonIds: _selectedAddons.toList(),
                          notes: _notesController.text.trim(),
                        ),
                      ),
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
}
