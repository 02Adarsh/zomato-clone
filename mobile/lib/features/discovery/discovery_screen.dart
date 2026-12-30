import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/dish_card.dart';
import '../../data/models/growth.dart';
import '../../data/repositories/growth_repository.dart';

enum DiscoveryMode { budget, healthy, collection, forYou }

/// One screen powering the budget hub, healthy mode, "What's on your mind"
/// collections and the personalised rail — all imagery comes from the backend.
class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({
    super.key,
    required this.mode,
    this.slug,
    this.title,
    this.subtitle,
  });

  final DiscoveryMode mode;
  final String? slug;
  final String? title;
  final String? subtitle;

  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> {
  final _repo = GrowthRepository();
  bool _loading = true;
  String? _error;
  List<DishTile> _items = [];
  List<MealPlan> _plans = [];
  String _headline = '';
  String _collectionImage = '';
  int _maxCalories = 550;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      switch (widget.mode) {
        case DiscoveryMode.budget:
          _items = await _repo.budget();
          break;
        case DiscoveryMode.healthy:
          final result = await _repo.healthy(maxCalories: _maxCalories);
          _items = result.items;
          _plans = result.plans;
          break;
        case DiscoveryMode.collection:
          final result = await _repo.collection(widget.slug ?? '');
          _items = result.items;
          _collectionImage = result.collection?.image ?? '';
          _headline = result.collection?.subtitle ?? '';
          break;
        case DiscoveryMode.forYou:
          final result = await _repo.forYou();
          _items = result.items;
          _headline = result.headline;
          break;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _title {
    if (widget.title != null) return widget.title!;
    switch (widget.mode) {
      case DiscoveryMode.budget:
        return 'Meals under ₹250';
      case DiscoveryMode.healthy:
        return 'Healthy mode';
      case DiscoveryMode.forYou:
        return 'Picked for you';
      case DiscoveryMode.collection:
        return 'Collection';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text(_title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 28),
                    children: [
                      if (_collectionImage.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: AppImage(
                            url: _collectionImage,
                            height: 148,
                            borderRadius: 14,
                            label: _title,
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: Text(
                          _headline.isNotEmpty
                              ? _headline
                              : widget.subtitle ??
                                  (widget.mode == DiscoveryMode.healthy
                                      ? 'Lighter dishes, under $_maxCalories kcal'
                                      : 'Handpicked by the kitchen'),
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                      ),
                      if (widget.mode == DiscoveryMode.healthy)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Wrap(
                            spacing: 8,
                            children: [350, 450, 550, 700]
                                .map((limit) => ChoiceChip(
                                      label: Text('≤ $limit kcal',
                                          style: const TextStyle(fontSize: 11.5)),
                                      selected: _maxCalories == limit,
                                      selectedColor: AppColors.primary.withValues(alpha: 0.12),
                                      onSelected: (_) {
                                        setState(() => _maxCalories = limit);
                                        _load();
                                      },
                                    ))
                                .toList(),
                          ),
                        ),
                      if (_plans.isNotEmpty) ...[
                        const SectionHeader(
                          title: 'Healthy subscriptions',
                          subtitle: 'Chef-portioned meals, delivered daily',
                        ),
                        ..._plans.map((plan) => _mealPlanCard(plan)),
                      ],
                      if (_items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: EmptyState(
                            title: 'Nothing here yet',
                            message: 'Try a different filter.',
                            emoji: '🍽️',
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 12,
                            mainAxisExtent: 198,
                          ),
                          itemCount: _items.length,
                          itemBuilder: (context, index) =>
                              DishRailCard(dish: _items[index], width: double.infinity),
                        ),
                    ],
                  ),
                ),
    );
  }

  Widget _mealPlanCard(MealPlan plan) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.name,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        '${plan.days} days · ${plan.mealsPerDay} meals/day · '
                        '${plan.caloriesPerDay} kcal',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Text('₹${plan.totalPrice.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
              ],
            ),
            const SizedBox(height: 6),
            Text(plan.description,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Row(
              children: [
                ...plan.tags.take(2).map((tag) => Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(tag,
                          style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.success,
                              fontWeight: FontWeight.w700)),
                    )),
                const Spacer(),
                SizedBox(
                  height: 30,
                  child: OutlinedButton(
                    onPressed: () async {
                      try {
                        final message = await _repo.subscribeMealPlan(plan.id);
                        if (!context.mounted) return;
                        AppSnack.show(context, message);
                      } catch (e) {
                        if (context.mounted) AppSnack.show(context, e.toString(), error: true);
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.primary),
                      foregroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: const Text('Subscribe',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
