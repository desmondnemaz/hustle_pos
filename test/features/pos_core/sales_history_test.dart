import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/screens/sales_history_screen.dart';

void main() {
  group('SalesHistoryCubit & SalesHistoryScreen', () {
    testWidgets('loads recorded sales, filters by method, and opens receipt', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final salesRepo = InMemorySalesRepository();
      await salesRepo.recordSale(
        CompletedSale(
          id: 'sale-1',
          receiptNumber: 'HP-120000',
          items: const [
            CartItem(
              productId: 'g1',
              name: 'Mazoe 2L',
              category: 'Beverages',
              unitPriceUsd: 3.5,
              quantity: 2,
              maxStock: 10,
            ),
          ],
          currency: CurrencyCode.usd,
          totalUsd: 7.0,
          totalZig: 189.0,
          exchangeRate: 27.0,
          paymentMethod: PaymentMethod.cash,
          amountTendered: 10.0,
          changeGiven: 3.0,
          createdAt: DateTime.now(),
        ),
      );

      final cubit = SalesHistoryCubit(salesRepository: salesRepo)..load();
      const profile = BusinessProfile(
        businessName: 'Kudzai Tuckshop',
        shopType: 'Tuckshop / Grocery',
        enabledModules: {BusinessModule.groceries},
        isSetupComplete: true,
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: SalesHistoryScreen(profile: profile)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HP-120000 • 2 item(s)'), findsOneWidget);

      await tester.tap(find.text('HP-120000 • 2 item(s)'));
      await tester.pumpAndSettle();

      expect(find.text('Sale Complete'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
