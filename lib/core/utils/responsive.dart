import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';

/// Screen size classifications for HustlePOS across phone, tablet, and desktop.
enum ScreenSize {
  /// Phones and narrow windows (`width < 600`).
  mobile,

  /// Tablets and large landscape phones (`600 <= width < 1024`).
  tablet,

  /// Desktop terminals, POS monitors, and wide web windows (`width >= 1024`).
  desktop,
}

/// Breakpoint thresholds and responsive calculation helpers.
abstract final class ResponsiveBreakpoints {
  static const double tablet = 600;
  static const double desktop = 1024;

  static ScreenSize fromWidth(double width) {
    if (width >= desktop) return ScreenSize.desktop;
    if (width >= tablet) return ScreenSize.tablet;
    return ScreenSize.mobile;
  }

  /// Calculates an appropriate grid column count for POS product/category grids
  /// based on available [width].
  static int productGridColumns(
    double width, {
    double minTileWidth = AppSpacing.posProductTileMinWidth,
    int minColumns = 2,
    int maxColumns = 6,
  }) {
    final count = (width / minTileWidth).floor();
    return count.clamp(minColumns, maxColumns);
  }
}

/// Convenience responsive getters backed by [MediaQuery].
extension ResponsiveContextX on BuildContext {
  Size get screenDimensions => MediaQuery.sizeOf(this);

  double get screenWidth => screenDimensions.width;

  double get screenHeight => screenDimensions.height;

  EdgeInsets get safeViewPadding => MediaQuery.viewPaddingOf(this);

  ScreenSize get screenSize => ResponsiveBreakpoints.fromWidth(screenWidth);

  bool get isMobile => screenSize == ScreenSize.mobile;

  bool get isTablet => screenSize == ScreenSize.tablet;

  bool get isDesktop => screenSize == ScreenSize.desktop;

  int gridColumns({
    double minTileWidth = AppSpacing.posProductTileMinWidth,
    int minColumns = 2,
    int maxColumns = 6,
  }) {
    return ResponsiveBreakpoints.productGridColumns(
      screenWidth,
      minTileWidth: minTileWidth,
      minColumns: minColumns,
      maxColumns: maxColumns,
    );
  }

  /// Returns a value tailored to the current [ScreenSize].
  T responsiveValue<T>({
    required T mobile,
    T? tablet,
    T? desktop,
  }) {
    switch (screenSize) {
      case ScreenSize.desktop:
        return desktop ?? tablet ?? mobile;
      case ScreenSize.tablet:
        return tablet ?? mobile;
      case ScreenSize.mobile:
        return mobile;
    }
  }

  EdgeInsets get responsivePagePadding => responsiveValue(
        mobile: AppSpacing.pagePaddingMobile,
        tablet: AppSpacing.pagePaddingTablet,
        desktop: AppSpacing.pagePaddingTablet,
      );
}

/// Builds different layouts based on [MediaQuery] screen width (or parent
/// constraints when [useMediaQuery] is false).
class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
    this.useMediaQuery = true,
  });

  final WidgetBuilder mobile;
  final WidgetBuilder? tablet;
  final WidgetBuilder? desktop;
  final bool useMediaQuery;

  @override
  Widget build(BuildContext context) {
    if (useMediaQuery) {
      return _buildForSize(context, context.screenSize);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = ResponsiveBreakpoints.fromWidth(constraints.maxWidth);
        return _buildForSize(context, size);
      },
    );
  }

  Widget _buildForSize(BuildContext context, ScreenSize size) {
    switch (size) {
      case ScreenSize.desktop:
        return (desktop ?? tablet ?? mobile)(context);
      case ScreenSize.tablet:
        return (tablet ?? mobile)(context);
      case ScreenSize.mobile:
        return mobile(context);
    }
  }
}

/// Centers and constrains content to [maxWidth] on wide desktop screens
/// while using the full available width on mobile and tablet.
class ResponsiveMaxWidth extends StatelessWidget {
  const ResponsiveMaxWidth({
    super.key,
    required this.child,
    this.maxWidth = 1100,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    if (!context.isDesktop) return child;
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Adaptive POS split-pane layout.
///
/// On tablet and desktop, renders [primary] (e.g. product catalog) beside
/// [secondary] (e.g. active cart/receipt panel). On mobile, renders [primary]
/// with an optional [mobileBottomBar] (e.g. sticky cart summary button).
class PosAdaptiveSplitView extends StatelessWidget {
  const PosAdaptiveSplitView({
    super.key,
    required this.primary,
    required this.secondary,
    this.mobileBottomBar,
    this.primaryFlex = 3,
    this.secondaryFlex = 2,
    this.secondaryMaxWidth = 420,
  });

  final Widget primary;
  final Widget secondary;
  final Widget? mobileBottomBar;
  final int primaryFlex;
  final int secondaryFlex;
  final double secondaryMaxWidth;

  @override
  Widget build(BuildContext context) {
    final width = context.screenWidth;
    final size = ResponsiveBreakpoints.fromWidth(width);
    if (size == ScreenSize.mobile) {
      return Column(
        children: [
          Expanded(child: primary),
          ?mobileBottomBar,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: primaryFlex, child: primary),
        const VerticalDivider(width: 1),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: secondaryMaxWidth),
          child: SizedBox(
            width: width * (secondaryFlex / (primaryFlex + secondaryFlex)),
            child: secondary,
          ),
        ),
      ],
    );
  }
}
