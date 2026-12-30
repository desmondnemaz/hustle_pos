import 'package:flutter/material.dart';

/// Brand, semantic, and currency color tokens for HustlePOS.
///
/// Inspired by clean self-checkout POS terminals: crisp white surfaces,
/// cool neutral dividers, dark slate utility bars, and vibrant green CTAs.
abstract final class AppColors {
  // Brand - Fresh POS Green
  static const Color primary = Color(0xFF22A847); // Vibrant checkout CTA green
  static const Color primaryDark = Color(0xFF167D34); // Header & emphasis green
  static const Color primaryLight = Color(0xFF4ADE80); // Dark mode primary
  static const Color primarySoft = Color(0xFFEAF7ED); // Soft green pill fill

  // Accent - Warm Gold (Discounts, Favorites, ZiG highlights)
  static const Color secondary = Color(0xFFD97706);
  static const Color secondaryLight = Color(0xFFFACC15);

  // Dark Slate Utility Bar (Bottom / Footer anchor)
  static const Color slateBar = Color(0xFF2F363C);
  static const Color slateBarForeground = Color(0xFFFFFFFF);

  // Surfaces - Light
  static const Color lightBackground = Color(0xFFF6F7F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFEEF1F4);
  static const Color lightBorder = Color(0xFFE2E6EA);
  static const Color lightTextPrimary = Color(0xFF14181F);
  static const Color lightTextSecondary = Color(0xFF646E78);

  // Surfaces - Dark
  static const Color darkBackground = Color(0xFF121619);
  static const Color darkSurface = Color(0xFF1B2126);
  static const Color darkSurfaceVariant = Color(0xFF262E35);
  static const Color darkBorder = Color(0xFF343E47);
  static const Color darkTextPrimary = Color(0xFFF3F5F7);
  static const Color darkTextSecondary = Color(0xFF9CA6B0);

  // Semantic Status
  static const Color success = Color(0xFF167D34);
  static const Color successContainerLight = Color(0xFFEAF7ED);
  static const Color successContainerDark = Color(0xFF14532D);

  static const Color warning = Color(0xFFB45309);
  static const Color warningContainerLight = Color(0xFFFEF3C7);
  static const Color warningContainerDark = Color(0xFF78350F);

  static const Color danger = Color(0xFFDC2626);
  static const Color dangerContainerLight = Color(0xFFFEE2E2);
  static const Color dangerContainerDark = Color(0xFF7F1D1D);

  static const Color info = Color(0xFF0284C7);
  static const Color infoContainerLight = Color(0xFFE0F2FE);
  static const Color infoContainerDark = Color(0xFF0C4A6E);

  // Dual-currency badges (USD & ZiG)
  static const Color usdBadge = Color(0xFF167D34);
  static const Color usdBadgeContainerLight = Color(0xFFEAF7ED);
  static const Color usdBadgeContainerDark = Color(0xFF064E3B);

  static const Color zigBadge = Color(0xFFB45309);
  static const Color zigBadgeContainerLight = Color(0xFFFEF08A);
  static const Color zigBadgeContainerDark = Color(0xFF78350F);
}
