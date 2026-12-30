import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class RatingBadge extends StatelessWidget {
  const RatingBadge({
    super.key,
    required this.rating,
    this.count,
    this.compact = false,
  });

  final double rating;
  final int? count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = rating >= 4
        ? AppColors.ratingGreen
        : rating >= 3
            ? AppColors.warning
            : AppColors.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 6, vertical: compact ? 2 : 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                rating.toStringAsFixed(1),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 10.5 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.star_rounded, color: Colors.white, size: compact ? 11 : 13),
            ],
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 5),
          Text(
            count! >= 1000 ? '${(count! / 1000).toStringAsFixed(1)}k' : '$count',
            style: const TextStyle(fontSize: 11, color: AppColors.textTertiary),
          ),
        ],
      ],
    );
  }
}
