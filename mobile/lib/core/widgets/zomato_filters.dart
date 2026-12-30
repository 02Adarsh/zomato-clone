import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_colors.dart';
import 'common.dart';
import '../../state/home_provider.dart';

/// Zomato's "Filters and sorting" sheet exactly like the app: a floating ✕
/// above the sheet, left icon rail (Sort By / Time / Rating / Dish Price /
/// Trust Markers), soft grey section cards holding white option cards, and a
/// Close / Show results footer.
Future<void> showZomatoFilters(BuildContext context, {VoidCallback? onApply}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => const _ZomatoFilterSheet(),
  ).then((_) => onApply?.call());
}

class _ZomatoFilterSheet extends StatefulWidget {
  const _ZomatoFilterSheet();

  @override
  State<_ZomatoFilterSheet> createState() => _ZomatoFilterSheetState();
}

class _ZomatoFilterSheetState extends State<_ZomatoFilterSheet> {
  String tab = 'sort';
  late String _initialSort;
  late double? _initialRating;
  late bool _initialVeg;
  bool _dirty = false;

  static const _rail = [
    ('sort', 'Sort By', Icons.swap_vert),
    ('time', 'Time', Icons.schedule),
    ('rating', 'Rating', Icons.star_border),
    ('price', 'Dish Price', Icons.currency_rupee),
    ('trust', 'Trust Markers', Icons.verified_user_outlined),
  ];

  @override
  void initState() {
    super.initState();
    final home = context.read<HomeProvider>();
    _initialSort = home.sort;
    _initialRating = home.minRating;
    _initialVeg = home.vegOnly;
  }

  void _touch() => setState(() => _dirty = true);

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeProvider>();
    return Stack(
      children: [
        // sheet body starts a little below the top so the ✕ can float above it
        Padding(
          padding: const EdgeInsets.only(top: 34),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                    child: Row(
                      children: [
                        const Text('Filters and sorting',
                            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                        const Spacer(),
                        GestureDetector(
                          onTap: () {
                            home.setSort('popular');
                            home.setMinRating(null);
                            home.setVegOnly(false);
                            home.explore();
                            setState(() => _dirty = true);
                          },
                          child: const Text('Clear all',
                              style: TextStyle(fontSize: 13.5, color: Color(0xFF9A9A9A))),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 92,
                          color: const Color(0xFFF7F7F9),
                          child: ListView(
                            padding: EdgeInsets.zero,
                            children: [
                              for (final item in _rail) _railTile(item.$1, item.$2, item.$3),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                            children: [
                              if (tab == 'sort') _sortSection(home),
                              if (tab == 'time') _timeSection(home),
                              if (tab == 'rating') _ratingSection(home),
                              if (tab == 'price') _priceSection(home),
                              if (tab == 'trust') _trustSection(home),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0xFFEDEDED))),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Close',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1C1C1C))),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              onPressed: _dirty
                                  ? () {
                                      home.explore();
                                      Navigator.pop(context);
                                    }
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE23744),
                                disabledBackgroundColor: const Color(0xFFEDEDF1),
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              child: Text('Show results',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _dirty ? Colors.white : const Color(0xFF9A9A9A),
                                  )),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // floating ✕
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Center(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Color(0xFF3A3A3A), shape: BoxShape.circle),
                child: const Icon(Icons.close, color: Colors.white, size: 20),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _railTile(String key, String label, IconData icon) {
    final active = tab == key;
    return GestureDetector(
      onTap: () => setState(() => tab = key),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: active ? const Color(0xFFE23744) : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: active ? const Color(0xFFE23744) : const Color(0xFF8A8A8A)),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? const Color(0xFF1C1C1C) : const Color(0xFF8A8A8A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(String title, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F4F7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  Widget _option({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF2E7D32),
    bool chevron = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: chevron ? 48 : 76,
        padding: EdgeInsets.symmetric(horizontal: chevron ? 14 : 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFFE23744) : Colors.white,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: chevron
            ? Row(
                children: [
                  Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
                  if (selected) const Icon(Icons.check, size: 16, color: Color(0xFFE23744)),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: iconColor),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? const Color(0xFFE23744) : const Color(0xFF1C1C1C),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _sortSection(HomeProvider home) {
    const sorts = {
      'popular': 'Relevance',
      'rating': 'Rating: high to low',
      'delivery_time': 'Delivery time',
      'price_low': 'Cost: low to high',
      'price_high': 'Cost: high to low',
    };
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F4F7),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Text('Sort by',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(sorts[home.sort] ?? 'Relevance',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFFE23744))),
              const Icon(Icons.keyboard_arrow_down, size: 18, color: Color(0xFFE23744)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final entry in sorts.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _option(
              icon: Icons.sort,
              label: entry.value,
              selected: home.sort == entry.key,
              chevron: true,
              onTap: () {
                home.setSort(entry.key);
                _touch();
              },
            ),
          ),
      ],
    );
  }

  Widget _timeSection(HomeProvider home) {
    return _group(
      'Time',
      Row(
        children: [
          Expanded(
            child: _option(
              icon: Icons.calendar_month_outlined,
              iconColor: const Color(0xFF1C1C1C),
              label: 'Schedule',
              selected: false,
              onTap: () => AppSnack.show(context, 'Scheduled delivery slots open at checkout.'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _option(
              icon: Icons.bolt,
              label: 'Near & Fast',
              selected: home.sort == 'delivery_time',
              onTap: () {
                home.setSort('delivery_time');
                _touch();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratingSection(HomeProvider home) {
    return _group(
      'Restaurant Rating',
      Row(
        children: [
          Expanded(
            child: _option(
              icon: Icons.star,
              label: 'Rated 3.5+',
              selected: home.minRating == 3.5,
              onTap: () {
                home.setMinRating(home.minRating == 3.5 ? null : 3.5);
                _touch();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _option(
              icon: Icons.star,
              label: 'Rated 4.0+',
              selected: home.minRating == 4.0,
              onTap: () {
                home.setMinRating(home.minRating == 4.0 ? null : 4.0);
                _touch();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceSection(HomeProvider home) {
    return _group(
      'Dish Price',
      Row(
        children: [
          for (final option in [
            ('Under\n₹250', 'price_low'),
            ('₹250 –\n₹400', 'mid'),
            ('Above\n₹400', 'price_high'),
          ])
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: option.$2 == 'price_high' ? 0 : 8),
                child: _option(
                  icon: Icons.currency_rupee,
                  label: option.$1,
                  selected: option.$2 == 'mid'
                      ? home.priceBand == 'mid'
                      : option.$2 == 'price_low'
                          ? home.priceBand == 'low'
                          : home.priceBand == 'high',
                  onTap: () {
                    home.setPriceBand(option.$2 == 'mid'
                        ? 'mid'
                        : option.$2 == 'price_low'
                            ? 'low'
                            : 'high');
                    _touch();
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _trustSection(HomeProvider home) {
    return _group(
      'Trust Markers',
      Row(
        children: [
          Expanded(
            child: _option(
              icon: Icons.eco_outlined,
              label: 'Pure Veg',
              selected: home.vegOnly,
              onTap: () {
                home.setVegOnly(!home.vegOnly);
                _touch();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _option(
              icon: Icons.photo_camera_outlined,
              iconColor: const Color(0xFF8A8A8A),
              label: 'Photos',
              selected: home.photosOnly,
              onTap: () {
                home.setPhotosOnly(!home.photosOnly);
                _touch();
              },
            ),
          ),
        ],
      ),
    );
  }
}
