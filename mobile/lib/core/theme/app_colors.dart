import 'package:flutter/material.dart';

/// Zomato-inspired palette.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFFE23744);
  static const Color primaryDark = Color(0xFFB3202C);
  static const Color accent = Color(0xFFF5A623);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFEF6C00);
  static const Color info = Color(0xFF1565C0);

  static const Color veg = Color(0xFF2E7D32);
  static const Color nonVeg = Color(0xFFB3202C);

  static const Color textPrimary = Color(0xFF1C1C1C);
  static const Color textSecondary = Color(0xFF696969);
  static const Color textTertiary = Color(0xFF9E9E9E);
  static const Color divider = Color(0xFFEFEFEF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color canvas = Color(0xFFF7F7F7);

  static const Color gold = Color(0xFFDB7C26);
  static const Color ratingGreen = Color(0xFF24963F);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFFE23744), Color(0xFFFF6B4A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkGradient = LinearGradient(
    colors: [Color(0xFF1C1C1C), Color(0xFF3A3A3A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
