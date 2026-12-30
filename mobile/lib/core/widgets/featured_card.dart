import 'package:flutter/material.dart';

import '../../data/models/catalog.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'app_image.dart';
import 'motion.dart';

/// Zomato's home-feed "Featured" card: a big edge-to-edge photo with a dish
/// chip on the left, a bookmark on the right, page dots, and the name / rating
/// / time / offer lines underneath on white.
class FeaturedRestaurantCard extends StatelessWidget {
  const FeaturedRestaurantCard({
    super.key,
    required this.restaurant,
    this.dishLabel,
    this.onTap,
    this.onBookmark,
  });

  final Restaurant restaurant;

  /// e.g. "Chicken curry • ₹182" — the dish chip on the photo.
  final String? dishLabel;
  final VoidCallback? onTap;
  final VoidCallback? onBookmark;

  @override
  Widget build(BuildContext context) {
    final km = restaurant.distanceKm;
    final meta = [
      restaurant.deliveryTimeLabel,
      if (km != null) Formatters.km(km),
    ].where((e) => e.isNotEmpty).join(' | ');
    final offer = restaurant.offerText;

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 196,
                    child: AppImage(url: restaurant.image, label: restaurant.name),
                  ),
                ),
                // dish chip
                if (dishLabel != null)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xE6161616),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        dishLabel!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: InkResponse(
                    onTap: onBookmark,
                    radius: 22,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        restaurant.isFavorite ? Icons.bookmark : Icons.bookmark_border,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                // page dots, exactly like Zomato's stacked photo dots
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 8,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(6, (i) {
                      final active = i == 0;
                      return Container(
                        width: active ? 6 : 5,
                        height: active ? 6 : 5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: active ? Colors.white : Colors.white.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    restaurant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                _RatingPill(rating: restaurant.rating),
              ],
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.schedule, size: 13, color: Color(0xFF4A4A4A)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF3D3D3D)),
                    ),
                  ),
                ],
              ),
            ],
            if (offer != null && offer.isNotEmpty) ...[
              const SizedBox(height: 5),
              Row(
                children: [
                  const _PercentIcon(),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      offer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF2C2C2C),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (restaurant.isVegOnly) ...[
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.success, width: 1.4),
                    ),
                    child: const Center(
                      child: Icon(Icons.circle, size: 4, color: AppColors.success),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text('Pure Veg restaurant',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF2F7D4F))),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.success,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star, size: 10, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            rating <= 0 ? 'New' : rating.toStringAsFixed(1),
            style: const TextStyle(
                color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _PercentIcon extends StatelessWidget {
  const _PercentIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      decoration: const BoxDecoration(color: Color(0xFF1E63D0), shape: BoxShape.circle),
      child: const Icon(Icons.percent, size: 9, color: Colors.white),
    );
  }
}
