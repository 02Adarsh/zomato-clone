import 'package:flutter/material.dart';

import '../../data/models/catalog.dart';
import '../theme/app_colors.dart';
import 'motion.dart';
import '../utils/formatters.dart';
import 'app_image.dart';
import 'common.dart';
import 'rating_badge.dart';

/// Horizontal card used in the home feed lists.
class RestaurantCard extends StatelessWidget {
  const RestaurantCard({super.key, required this.restaurant, this.onTap, this.onFavorite});

  final Restaurant restaurant;
  final VoidCallback? onTap;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.divider),
        ),
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AppImage(
                  url: restaurant.image,
                  width: 104,
                  height: 104,
                  borderRadius: 10,
                  label: restaurant.name,
                ),
                if (restaurant.offerText != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xCC000000), Color(0x00000000)],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
                      ),
                      child: Text(
                        restaurant.offerText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          restaurant.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (onFavorite != null)
                        InkWell(
                          onTap: onFavorite,
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              restaurant.isFavorite ? Icons.favorite : Icons.favorite_border,
                              size: 18,
                              color: restaurant.isFavorite
                                  ? AppColors.primary
                                  : AppColors.textTertiary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      RatingBadge(rating: restaurant.rating, count: restaurant.ratingCount),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '• ${restaurant.deliveryTimeLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    restaurant.cuisineLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        '${restaurant.locality}${restaurant.distanceKm != null ? ' · ${Formatters.km(restaurant.distanceKm)}' : ''}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textTertiary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (restaurant.isPromoted)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Pill(label: 'PROMOTED', color: AppColors.textSecondary),
                        ),
                      if (restaurant.isVegOnly)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Pill(label: 'PURE VEG', color: AppColors.veg),
                        ),
                      if (!restaurant.isOpen)
                        const Pill(label: 'CLOSED', color: AppColors.primary),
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
}

/// Vertical, image-first card used in horizontal carousels.
class RestaurantTile extends StatelessWidget {
  const RestaurantTile({super.key, required this.restaurant, this.onTap, this.width});

  final Restaurant restaurant;
  final VoidCallback? onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width ?? 190,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AppImage(
                  url: restaurant.image,
                  width: width ?? 190,
                  height: 110,
                  borderRadius: 12,
                  label: restaurant.name,
                ),
                if (restaurant.offerText != null)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        restaurant.offerText!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              restaurant.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                RatingBadge(rating: restaurant.rating, compact: true),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    restaurant.deliveryTimeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
