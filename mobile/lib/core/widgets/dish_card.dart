import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/growth.dart';
import '../../state/cart_provider.dart';
import '../theme/app_colors.dart';
import 'app_image.dart';
import 'common.dart';

/// Circular dish photo used by the "What's on your mind" rail.
class DishCircle extends StatelessWidget {
  const DishCircle({
    super.key,
    required this.title,
    required this.image,
    this.onTap,
    this.size = 68,
    this.selected = false,
  });

  final String title;
  final String image;
  final VoidCallback? onTap;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(size),
      child: SizedBox(
        width: size + 12,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.divider),
              ),
              child: AppImage(
                url: image,
                width: size,
                height: size,
                borderRadius: size,
                label: title,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            if (selected) ...[
              const SizedBox(height: 3),
              Container(width: 42, height: 3, color: const Color(0xFFE23744)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact dish card with a real photo, price and one-tap add to cart.
class DishRailCard extends StatelessWidget {
  const DishRailCard({
    super.key,
    required this.dish,
    this.width = 158,
    this.onTap,
  });

  final DishTile dish;
  final double width;
  final VoidCallback? onTap;

  Future<void> _add(BuildContext context) async {
    final cart = context.read<CartProvider>();
    var ok = await cart.addItem(menuItemId: dish.id);
    if (!ok && context.mounted) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Start a new cart?'),
          content: Text('Your cart has items from another restaurant. '
              'Add ${dish.name} and start fresh?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep cart'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Start new'),
            ),
          ],
        ),
      );
      if (replace == true) {
        ok = await cart.addItem(menuItemId: dish.id, replace: true);
      }
    }
    if (context.mounted && ok) {
      AppSnack.show(context, '${dish.name} added to cart');
    } else if (context.mounted && cart.error != null) {
      AppSnack.show(context, cart.error!, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AppImage(
                  url: dish.image,
                  width: width,
                  height: 104,
                  borderRadius: 12,
                  label: dish.name,
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Icon(
                      Icons.circle,
                      size: 8,
                      color: dish.isVeg ? const Color(0xFF1B8A2F) : const Color(0xFFB3261E),
                    ),
                  ),
                ),
                if (dish.calories != null)
                  Positioned(
                    bottom: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${dish.calories} kcal',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              dish.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  '₹${dish.price.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dish.restaurantName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 26,
              child: OutlinedButton(
                onPressed: () => _add(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  side: const BorderSide(color: AppColors.primary),
                  foregroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: const Text('ADD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal rail of dish cards with a section header.
class DishRail extends StatelessWidget {
  const DishRail({
    super.key,
    required this.title,
    required this.dishes,
    this.subtitle,
    this.onSeeAll,
    this.height = 214,
  });

  final String title;
  final String? subtitle;
  final List<DishTile> dishes;
  final VoidCallback? onSeeAll;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (dishes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: subtitle,
          actionLabel: onSeeAll == null ? null : 'See all',
          onAction: onSeeAll,
        ),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: dishes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) => DishRailCard(dish: dishes[index]),
          ),
        ),
      ],
    );
  }
}
