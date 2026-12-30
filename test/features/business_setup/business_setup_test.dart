import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/features/business_setup/data/business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_state.dart';
import 'package:hustle_pos/main.dart';

void main() {
  group('BusinessSetupCubit', () {
    test('toggles modules and validates before completing setup', () async {
      final repo = InMemoryBusinessSetupRepository();
      final cubit = BusinessSetupCubit(repository: repo);
      await cubit.load();

      expect(cubit.state.status, BusinessSetupStatus.editing);
      expect(
        cubit.state.profile.enabledModules,
        {BusinessModule.groceries},
      );

      // Empty name validation
      await cubit.completeSetup();
      expect(cubit.state.status, BusinessSetupStatus.editing);
      expect(cubit.state.errorMessage, isNotNull);

      // Toggle off groceries -> empty modules validation
      cubit.updateBusinessName('Chipo Bottle Store');
      cubit.toggleModule(BusinessModule.groceries);
      await cubit.completeSetup();
      expect(cubit.state.errorMessage, contains('at least one'));

      // Enable liquor and produce -> completes and persists
      cubit.toggleModule(BusinessModule.liquor);
      cubit.toggleModule(BusinessModule.produce);
      await cubit.completeSetup();

      expect(cubit.state.status, BusinessSetupStatus.completed);
      final saved = await repo.loadProfile();
      expect(saved.isSetupComplete, isTrue);
      expect(saved.businessName, 'Chipo Bottle Store');
      expect(
        saved.enabledModules,
        {BusinessModule.liquor, BusinessModule.produce},
      );
    });
  });

  group('BusinessSetupScreen stepped onboarding', () {
    testWidgets('completes 3-step onboarding on desktop and enters POS shell',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const HustlePosApp());
      await tester.pumpAndSettle();

      expect(find.byType(HustlePosWordmark), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Setup Summary'), findsOneWidget);

      // Step 1: Enter shop name and continue
      await tester.enterText(
        find.byType(TextField).first,
        'Kudzai Fresh & Liquor',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 2: Toggle modules, verify back navigation, then continue
      expect(find.text('Step 2 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous step'));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Liquor & Bottle Store'));
      await tester.tap(find.text('Butchery'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 3: Currency -> Start Selling
      expect(find.text('Step 3 of 3'), findsOneWidget);
      await tester.tap(find.text('Start Selling'));
      await tester.pumpAndSettle();

      expect(find.byType(HustlePosWordmark), findsOneWidget);
      expect(find.text("Today's Snapshot"), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly on mobile width without overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(380, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const HustlePosApp());
      await tester.pumpAndSettle();

      expect(find.byType(HustlePosWordmark), findsOneWidget);
      expect(find.text('Step 1 of 3'), findsWidgets);
      expect(find.text('Continue'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
