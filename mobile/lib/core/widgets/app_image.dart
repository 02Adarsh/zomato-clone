import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../theme/app_colors.dart';

/// Network image with a branded gradient fallback — used everywhere so a
/// missing/failed image never breaks a layout.
class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    this.label,
    this.fallbackColor,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final String? label;

  /// Optional colour for the placeholder gradient (banner + promo tiles).
  final Color? fallbackColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final resolved = AppConfig.mediaUrl(url);

    Widget fallback() => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            gradient: fallbackColor == null
                ? AppColors.primaryGradient
                : LinearGradient(
                    colors: [
                      fallbackColor!,
                      Color.lerp(fallbackColor, Colors.black, 0.35) ?? fallbackColor!,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
          ),
          child: Center(
            child: Text(
              (label != null && label!.trim().isNotEmpty)
                  ? label!.trim().substring(0, 1).toUpperCase()
                  : '🍽️',
              style: TextStyle(
                fontSize: (height ?? 80) * 0.32,
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );

    if (resolved.isEmpty) {
      return ClipRRect(borderRadius: radius, child: fallback());
    }

    return ClipRRect(
      borderRadius: radius,
      child: CachedNetworkImage(
        imageUrl: resolved,
        width: width,
        height: height,
        fit: fit,
        placeholder: (context, _) => Container(
          width: width,
          height: height,
          color: AppColors.divider,
          child: const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
            ),
          ),
        ),
        errorWidget: (context, _, __) => fallback(),
      ),
    );
  }
}
