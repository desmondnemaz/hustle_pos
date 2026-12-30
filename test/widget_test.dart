import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/features/business_setup/data/business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/main.dart';

InMemoryBusinessSetupRepository _completedRepo() {
  return InMemoryBusinessSetupRepository(
    initialProfile: const BusinessProfile(
      businessName: 'HustlePOS Demo',
      shopType: 'Tuckshop / Grocery',
      enabledModules: {BusinessModule.groceries},
      isSetupComplete: true,
    ),
  );
}

void main() {
  group('ResponsiveBreakpoints', () {
    test('classifies mobile, tablet, and desktop widths accurately', () {
      expect(ResponsiveBreakpoints.fromWidth(360), ScreenSize.mobile);
      expect(ResponsiveBreakpoints.fromWidth(599), ScreenSize.mobile);
      expect(ResponsiveBreakpoints.fromWidth(600), ScreenSize.tablet);
      expect(ResponsiveBreakpoints.fromWidth(1023), ScreenSize.tablet);
      expect(ResponsiveBreakpoints.fromWidth(1024), ScreenSize.desktop);
      expect(ResponsiveBreakpoints.fromWidth(1440), ScreenSize.desktop);
    });

    test('computes clamped product grid columns', () {
      expect(ResponsiveBreakpoints.productGridColumns(200), 2);
      expect(ResponsiveBreakpoints.productGridColumns(450), 3);
      expect(ResponsiveBreakpoints.productGridColumns(1200), 6);
    });
  });

  group('AppTheme & PosThemeExtension', () {
    test('light and dark themes register PosThemeExtension', () {
      expect(
        AppTheme.light.extension<PosThemeExtension>(),
        PosThemeExtension.light,
      );
      expect(
        AppTheme.dark.extension<PosThemeExtension>(),
        PosThemeExtension.dark,
      );
    });
  });

  group('HustlePosApp & PosAdaptiveSplitView', () {
    testWidgets('renders mobile layout under 600px and toggles theme', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        HustlePosApp(
          initialThemeMode: ThemeMode.light,
          setupRepository: _completedRepo(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HustlePosWordmark), findsWidgets);
      expect(find.text("Today's Snapshot"), findsOneWidget);
      expect(find.text('New Sale'), findsOneWidget);

      await tester.tap(find.text('New Sale'));
      await tester.pumpAndSettle();

      expect(find.text('Cart (0) • \$0.00'), findsOneWidget);
      expect(find.text('Charge USD / ZiG'), findsNothing);

      await tester.tap(find.byIcon(Icons.dark_mode));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.light_mode), findsOneWidget);
    });

    testWidgets('renders split-pane layout at 1024px+', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        HustlePosApp(
          initialThemeMode: ThemeMode.light,
          setupRepository: _completedRepo(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Today's Snapshot"), findsOneWidget);
      await tester.tap(find.text('New Sale'));
      await tester.pumpAndSettle();

      expect(find.text('Current Sale (0)'), findsOneWidget);
      expect(find.text('Charge USD / ZiG'), findsOneWidget);
      expect(find.text('Cart (0) • \$0.00'), findsNothing);
    });

    testWidgets('renders without overflow on narrow mobile and tablet widths', (
      WidgetTester tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      for (final size in const [Size(320, 600), Size(620, 600)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          HustlePosApp(
            initialThemeMode: ThemeMode.light,
            setupRepository: _completedRepo(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
