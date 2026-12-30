import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_colors.dart';

/// Custom [ThemeExtension] carrying POS-specific semantic and currency colors.
@immutable
class PosThemeExtension extends ThemeExtension<PosThemeExtension> {
  const PosThemeExtension({
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.dangerContainer,
    required this.info,
    required this.infoContainer,
    required this.usdColor,
    required this.usdContainer,
    required this.zigColor,
    required this.zigContainer,
    required this.utilityBar,
    required this.utilityBarForeground,
  });

  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color danger;
  final Color dangerContainer;
  final Color info;
  final Color infoContainer;
  final Color usdColor;
  final Color usdContainer;
  final Color zigColor;
  final Color zigContainer;
  final Color utilityBar;
  final Color utilityBarForeground;

  static const PosThemeExtension light = PosThemeExtension(
    success: AppColors.success,
    successContainer: AppColors.successContainerLight,
    warning: AppColors.warning,
    warningContainer: AppColors.warningContainerLight,
    danger: AppColors.danger,
    dangerContainer: AppColors.dangerContainerLight,
    info: AppColors.info,
    infoContainer: AppColors.infoContainerLight,
    usdColor: AppColors.usdBadge,
    usdContainer: AppColors.usdBadgeContainerLight,
    zigColor: AppColors.zigBadge,
    zigContainer: AppColors.zigBadgeContainerLight,
    utilityBar: AppColors.slateBar,
    utilityBarForeground: AppColors.slateBarForeground,
  );

  static const PosThemeExtension dark = PosThemeExtension(
    success: Color(0xFF4ADE80),
    successContainer: AppColors.successContainerDark,
    warning: Color(0xFFFACC15),
    warningContainer: AppColors.warningContainerDark,
    danger: Color(0xFFF87171),
    dangerContainer: AppColors.dangerContainerDark,
    info: Color(0xFF38BDF8),
    infoContainer: AppColors.infoContainerDark,
    usdColor: Color(0xFF4ADE80),
    usdContainer: AppColors.usdBadgeContainerDark,
    zigColor: Color(0xFFFACC15),
    zigContainer: AppColors.zigBadgeContainerDark,
    utilityBar: Color(0xFF0D1013),
    utilityBarForeground: AppColors.slateBarForeground,
  );

  @override
  PosThemeExtension copyWith({
    Color? success,
    Color? successContainer,
    Color? warning,
    Color? warningContainer,
    Color? danger,
    Color? dangerContainer,
    Color? info,
    Color? infoContainer,
    Color? usdColor,
    Color? usdContainer,
    Color? zigColor,
    Color? zigContainer,
    Color? utilityBar,
    Color? utilityBarForeground,
  }) {
    return PosThemeExtension(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      danger: danger ?? this.danger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      usdColor: usdColor ?? this.usdColor,
      usdContainer: usdContainer ?? this.usdContainer,
      zigColor: zigColor ?? this.zigColor,
      zigContainer: zigContainer ?? this.zigContainer,
      utilityBar: utilityBar ?? this.utilityBar,
      utilityBarForeground: utilityBarForeground ?? this.utilityBarForeground,
    );
  }

  @override
  PosThemeExtension lerp(covariant PosThemeExtension? other, double t) {
    if (other is! PosThemeExtension) return this;
    return PosThemeExtension(
      success: Color.lerp(success, other.success, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      usdColor: Color.lerp(usdColor, other.usdColor, t)!,
      usdContainer: Color.lerp(usdContainer, other.usdContainer, t)!,
      zigColor: Color.lerp(zigColor, other.zigColor, t)!,
      zigContainer: Color.lerp(zigContainer, other.zigContainer, t)!,
      utilityBar: Color.lerp(utilityBar, other.utilityBar, t)!,
      utilityBarForeground:
          Color.lerp(utilityBarForeground, other.utilityBarForeground, t)!,
    );
  }
}

/// Convenience accessor for [PosThemeExtension] on [BuildContext].
extension PosThemeContextX on BuildContext {
  PosThemeExtension get posColors =>
      Theme.of(this).extension<PosThemeExtension>() ?? PosThemeExtension.light;
}
