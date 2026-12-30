import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../data/models/json_utils.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/cart_bar.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/restaurant_card.dart';
import '../../core/widgets/zomato_filters.dart';
import '../../core/widgets/zomato_nav.dart';
import '../../core/utils/formatters.dart';
import '../../state/cart_provider.dart';
import '../../state/home_provider.dart';
import '../../state/location_provider.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String _filterTab = 'sort';
  final _searchController = TextEditingController();
  Timer? _debounce;
  Timer? _suggestDebounce;
  final _suggestionFocus = FocusNode();
  List<Map<String, dynamic>> _suggestions = [];
  bool _loadingSuggestions = false;
  bool _showSuggestions = false;
  /// True when the screen was opened from voice search / a ?q= deep link.
  bool _fromQuery = false;
  static final List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final home = context.read<HomeProvider>();
      final location = context.read<LocationProvider>();
      // Voice search / deep links land here with ?q=...
      final spoken = GoRouterState.of(context).uri.queryParameters['q'];
      if (spoken != null && spoken.trim().isNotEmpty) {
        _searchController.text = spoken;
        home.setQuery(spoken);
        _remember(spoken);
        _fromQuery = true;
        _showSuggestions = false;
        _suggestionFocus.unfocus();
        setState(() {});
      }
      home.load(lat: location.latitude, lng: location.longitude, force: home.results.isEmpty);
      home.explore();
      context.read<CartProvider>().load(silent: true);
    });
    _suggestionFocus.addListener(() {
      if (!mounted) return;
      setState(() => _showSuggestions = _suggestionFocus.hasFocus);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _suggestDebounce?.cancel();
    _searchController.dispose();
    _suggestionFocus.dispose();
    super.dispose();
  }

  /// Live search suggestions (Zomato-style dropdown while typing).
  Future<void> _loadSuggestions(String value) async {
    final query = value.trim();
    if (query.length < 2) {
      if (mounted) setState(() => _suggestions = []);
      return;
    }
    setState(() => _loadingSuggestions = true);
    try {
      final data = asMap(await ApiClient.instance.get('/search/', query: {'q': query}));
      final restaurants = data['restaurants'];
      final dishes = data['dishes'];
      final items = <Map<String, dynamic>>[];
      if (restaurants is List) {
        for (final r in restaurants.take(4)) {
          final map = asMap(r);
          items.add({
            'type': 'restaurant',
            'title': '${map['name']}',
            'subtitle':
                '${map['locality'] ?? ''}${map['delivery_time_label'] != null ? ' · ${map['delivery_time_label']}' : ''}',
            'slug': '${map['slug']}',
            'rating': map['rating'],
          });
        }
      }
      if (dishes is List) {
        for (final d in dishes.take(5)) {
          final map = asMap(d);
          items.add({
            'type': 'dish',
            'title': '${map['name']}',
            'subtitle': 'in ${map['restaurant_name']} · ${map['price']}',
            'slug': '${map['restaurant_slug']}',
          });
        }
      }
      if (!mounted) return;
      setState(() {
        _suggestions = items;
        _loadingSuggestions = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingSuggestions = false);
    }
  }

  void _remember(String query) {
    final value = query.trim();
    if (value.isEmpty) return;
    _recentSearches.remove(value);
    _recentSearches.insert(0, value);
    if (_recentSearches.length > 6) _recentSearches.removeLast();
  }

  void _onSearchChanged(String value) {
    if (_fromQuery) setState(() => _fromQuery = false);
    final home = context.read<HomeProvider>();
    home.setQuery(value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => home.explore());
    _suggestDebounce?.cancel();
    _suggestDebounce = Timer(const Duration(milliseconds: 250), () => _loadSuggestions(value));
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeProvider>();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _suggestionFocus,
                      onChanged: _onSearchChanged,
                      onSubmitted: (value) {
                        _remember(value);
                        setState(() => _showSuggestions = false);
                        _onSearchChanged(value);
                      },
                      decoration: InputDecoration(
                        hintText: 'Restaurant, dish or cuisine',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _openFilters(context),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.divider),
                        borderRadius: BorderRadius.circular(10),
                        color: (home.vegOnly || home.minRating != null)
                            ? AppColors.primary.withValues(alpha: 0.08)
                            : Colors.white,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.tune,
                            size: 18,
                            color: (home.vegOnly || home.minRating != null)
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text('Filters',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: (home.vegOnly || home.minRating != null)
                                      ? AppColors.primary
                                      : AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip(
                    label: 'Pure Veg',
                    selected: home.vegOnly,
                    onTap: () => home.setVegOnly(!home.vegOnly),
                  ),
                  _chip(
                    label: 'Rating 4.0+',
                    selected: home.minRating == 4,
                    onTap: () => home.setMinRating(home.minRating == 4 ? null : 4),
                  ),
                  _chip(
                    label: 'Fast delivery',
                    selected: home.sort == 'delivery_time',
                    onTap: () => home.setSort(
                        home.sort == 'delivery_time' ? 'popular' : 'delivery_time'),
                  ),
                  _chip(
                    label: '₹ Low to High',
                    selected: home.sort == 'price_low',
                    onTap: () =>
                        home.setSort(home.sort == 'price_low' ? 'popular' : 'price_low'),
                  ),
                  ...home.cuisines.map(
                    (cuisine) => _chip(
                      label: '${cuisine.emoji} ${cuisine.name}',
                      selected: home.selectedCuisine == cuisine.slug,
                      onTap: () => home.setCuisine(cuisine.slug),
                    ),
                  ),
                ],
              ),
            ),
            if (_showSuggestions &&
                !_fromQuery &&
                _searchController.text.trim().isNotEmpty)
              Expanded(child: _suggestionsPanel()),
            if (!(_showSuggestions &&
                !_fromQuery &&
                _searchController.text.trim().isNotEmpty))
            Expanded(
              child: home.loading
                  ? const LoadingList(itemCount: 5)
                  : home.error != null
                      ? ErrorView(message: home.error!, onRetry: home.explore)
                      : home.results.isEmpty && home.dishResults.isEmpty
                          ? const EmptyState(
                              emoji: '🔍',
                              title: 'No matches found',
                              message: 'Try a different dish, cuisine or clear your filters.',
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                              children: [
                                if (!_fromQuery &&
                                    _searchController.text.trim().isEmpty &&
                                    home.searchQuery.trim().isEmpty &&
                                    home.selectedCuisine == null)
                                  ..._searchLanding(context, home),
                                if (home.dishResults.isNotEmpty) ...[
                                  const SectionHeader(
                                    title: 'Dishes',
                                    padding: EdgeInsets.fromLTRB(0, 6, 0, 8),
                                  ),
                                  ...home.dishResults.map((dish) => _dishTile(context, dish)),
                                  const SizedBox(height: 10),
                                ],
                                if (home.results.isNotEmpty) ...[
                                  SectionHeader(
                                    title: '${home.resultCount} restaurants',
                                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
                                  ),
                                  ...home.results.map(
                                    (restaurant) => Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: RestaurantCard(
                                        restaurant: restaurant,
                                        onTap: () =>
                                            context.push('/restaurant/${restaurant.slug}'),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ZomatoCartChip(),
          const ZomatoNavBar(active: 'delivery'),
        ],
      ),
    );
  }

  Widget _suggestionsPanel() {
    if (_loadingSuggestions && _suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 20),
        child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (_suggestions.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_recentSearches.isNotEmpty) ...[
            const Text('Recent searches',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _recentSearches
                  .map((query) => GestureDetector(
                        onTap: () {
                          _searchController.text = query;
                          _onSearchChanged(query);
                          _loadSuggestions(query);
                        },
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.canvas,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.history, size: 13,
                                  color: AppColors.textTertiary),
                              const SizedBox(width: 6),
                              Text(query, style: const TextStyle(fontSize: 11.5)),
                            ],
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 18),
          ],
          const Text('Popular searches',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['Biryani', 'Pizza', 'Paneer', 'Momos', 'Thali', 'Chinese']
                .map((query) => GestureDetector(
                      onTap: () {
                        _searchController.text = query;
                        _onSearchChanged(query);
                        _loadSuggestions(query);
                      },
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.divider),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(query, style: const TextStyle(fontSize: 11.5)),
                      ),
                    ))
                .toList(),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
      itemCount: _suggestions.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 52),
      itemBuilder: (context, index) {
        final item = _suggestions[index];
        final isDish = item['type'] == 'dish';
        return ListTile(
          onTap: () {
            _remember(_searchController.text);
            setState(() => _showSuggestions = false);
            _suggestionFocus.unfocus();
            context.push('/restaurant/${item['slug']}');
          },
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(isDish ? '🍽️' : '🏪', style: const TextStyle(fontSize: 15)),
            ),
          ),
          title: Text('${item['title']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          subtitle: Text('${item['subtitle']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5)),
          trailing: isDish
              ? null
              : Text('⭐ ${item['rating'] ?? '-'}',
                  style: const TextStyle(
                      fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.success)),
        );
      },
    );
  }

  Widget _chip({required String label, required bool selected, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _dishTile(BuildContext context, dish) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => context.push('/restaurant/${dish.restaurantSlug}'),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              AppImage(
                url: dish.image,
                width: 54,
                height: 54,
                borderRadius: 8,
                label: dish.name,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dish.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      '${Formatters.money(dish.price)} · ${dish.restaurantName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (dish.isVeg)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Pill(label: 'VEG', color: AppColors.veg),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the shared Zomato "Filters and sorting" sheet.
  void _openFilters(BuildContext context) {
    showZomatoFilters(context, onApply: () {
      if (mounted) setState(() {});
    });
  }

  /// Search landing: recent searches + "What's on your mind?" grid.
  List<Widget> _searchLanding(BuildContext context, HomeProvider home) {
    final dishes = home.mind.isNotEmpty
        ? home.mind.take(9).map((c) => (c.title, c.image)).toList()
        : home.cuisines.take(9).map((c) => (c.name, c.image)).toList();
    return [
      if (_recentSearches.isNotEmpty) ...[
        Row(
          children: [
            const Expanded(
              child: Text('YOUR RECENT SEARCHES',
                  style: TextStyle(
                      fontSize: 12.5,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF7A7A7A))),
            ),
            GestureDetector(
              onTap: () => setState(_recentSearches.clear),
              child: const Text('Clear',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFE23744))),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _recentSearches.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final term = _recentSearches[index];
              return GestureDetector(
                onTap: () {
                  _searchController.text = term;
                  _onSearchChanged(term);
                  setState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE4E4E4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule, size: 13, color: Color(0xFF8A8A8A)),
                      const SizedBox(width: 6),
                      Text(term, style: const TextStyle(fontSize: 12.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
      ],
      const Text("WHAT'S ON YOUR MIND?",
          style: TextStyle(
              fontSize: 12.5,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: Color(0xFF7A7A7A))),
      const SizedBox(height: 12),
      if (dishes.isNotEmpty)
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: dishes.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 14,
            childAspectRatio: 0.86,
          ),
          itemBuilder: (context, index) {
            final item = dishes[index];
            return GestureDetector(
              onTap: () => context.push('/collection/${item.$1.toLowerCase().replaceAll(' ', '-')}',
                  extra: {'title': item.$1, 'subtitle': ''}),
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AppImage(url: item.$2, label: item.$1),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(item.$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            );
          },
        ),
      const SizedBox(height: 20),
    ];
  }

  Widget _filterGroup({required String title, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _optionCard({
    required IconData icon,
    IconData? badge,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    String? trailing,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 74,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primary : const Color(0xFFE9E9E9),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (badge != null)
              Icon(badge, size: 20, color: AppColors.success)
            else
              Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
            if (trailing != null)
              Text(trailing,
                  style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
          ],
        ),
      ),
    );
  }

  Widget _sortSection(HomeProvider home, StateSetter setSheetState) {
    const sorts = {
      'popular': 'Relevance',
      'rating': 'Rating: high to low',
      'delivery_time': 'Delivery time',
      'price_low': 'Cost: low to high',
      'price_high': 'Cost: high to low',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Text('Sort by', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(sorts[home.sort] ?? 'Relevance',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final entry in sorts.entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(entry.value, style: const TextStyle(fontSize: 13.5)),
            trailing: home.sort == entry.key
                ? const Icon(Icons.check_circle, size: 18, color: AppColors.primary)
                : null,
            onTap: () {
              home.setSort(entry.key);
              setSheetState(() {});
            },
          ),
      ],
    );
  }

  Widget _timeSection(HomeProvider home, StateSetter setSheetState) {
    return _filterGroup(
      title: 'Time',
      child: Row(
        children: [
          Expanded(
            child: _optionCard(
              icon: Icons.calendar_month,
              label: 'Schedule',
              trailing: 'Pick a slot',
              selected: false,
              onTap: () => AppSnack.show(context, 'Scheduled orders arrive soon.'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _optionCard(
              icon: Icons.bolt,
              label: 'Near & Fast',
              selected: home.sort == 'delivery_time',
              onTap: () {
                home.setSort('delivery_time');
                setSheetState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratingSection(HomeProvider home, StateSetter setSheetState) {
    return _filterGroup(
      title: 'Restaurant Rating',
      child: Row(
        children: [
          Expanded(
            child: _optionCard(
              icon: Icons.star,
              badge: Icons.star,
              label: 'Rated 3.5+',
              selected: home.minRating == 3.5,
              onTap: () {
                home.setMinRating(home.minRating == 3.5 ? null : 3.5);
                setSheetState(() {});
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _optionCard(
              icon: Icons.star,
              badge: Icons.star,
              label: 'Rated 4.0+',
              selected: home.minRating == 4.0,
              onTap: () {
                home.setMinRating(home.minRating == 4.0 ? null : 4.0);
                setSheetState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceSection(HomeProvider home, StateSetter setSheetState) {
    return _filterGroup(
      title: 'Dish Price',
      child: Row(
        children: [
          for (final option in [
            ('Under ₹250', 'price_low'),
            ('₹250 – ₹400', 'mid'),
            ('Above ₹400', 'price_high'),
          ])
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: option.$2 == 'price_high' ? 0 : 8),
                child: _optionCard(
                  icon: Icons.currency_rupee,
                  badge: Icons.currency_rupee,
                  label: option.$1,
                  selected: option.$2 == 'mid'
                      ? home.priceBand == 'mid'
                      : option.$2 == 'price_low'
                          ? home.priceBand == 'low'
                          : home.priceBand == 'high',
                  onTap: () {
                    if (option.$2 == 'mid') {
                      home.setPriceBand(home.priceBand == 'mid' ? null : 'mid');
                    } else {
                      home.setPriceBand(option.$2 == 'price_low'
                          ? 'low'
                          : option.$2 == 'price_high'
                              ? 'high'
                              : null);
                    }
                    setSheetState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _trustSection(HomeProvider home, StateSetter setSheetState) {
    return _filterGroup(
      title: 'Trust Markers',
      child: Row(
        children: [
          Expanded(
            child: _optionCard(
              icon: Icons.eco_outlined,
              badge: Icons.check_circle,
              label: 'Pure Veg',
              selected: home.vegOnly,
              onTap: () {
                home.setVegOnly(!home.vegOnly);
                setSheetState(() {});
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _optionCard(
              icon: Icons.photo_camera_outlined,
              label: 'Photos',
              selected: home.photosOnly,
              onTap: () {
                home.setPhotosOnly(!home.photosOnly);
                setSheetState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }
}
