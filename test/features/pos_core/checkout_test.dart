import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/screens/checkout_screen.dart';

void main() {
  group('CheckoutCubit', () {
    test('adds items, enforces stock limit, and records sale', () async {
      final groceryRepo = InMemoryGroceryRepository();
      final salesRepo = InMemorySalesRepository(groceryRepository: groceryRepo);
      final cubit = CheckoutCubit(salesRepository: salesRepo);

      final item = GroceryProduct(
        id: 'groc-1',
        name: 'Mazoe Orange Crush 2L',
        category: 'Beverages',
        priceUsd: 3.5,
        stockQty: 2,
        updatedAt: DateTime.now(),
      );

      cubit.addProduct(item);
      cubit.addProduct(item);
      expect(cubit.state.totalItemCount, 2);
      expect(cubit.state.totalUsd, 7.0);

      // Exceeding available stock sets errorMessage
      cubit.addProduct(item);
      expect(cubit.state.errorMessage, contains('Only 2'));
      expect(cubit.state.totalItemCount, 2);

      final sale = await cubit.completeSale(
        currency: CurrencyCode.usd,
        paymentMethod: PaymentMethod.cash,
        amountTendered: 10.0,
        zigRatePerUsd: 27.0,
      );

      expect(sale, isNotNull);
      expect(sale!.changeGiven, closeTo(3.0, 0.001));
      expect(sale.changeLeft, 0);
      expect(cubit.state.isEmpty, isTrue);
      expect(salesRepo.sales, hasLength(1));

      // Customer leaves change with name/phone
      cubit.addProduct(item);
      final leftChangeSale = await cubit.completeSale(
        currency: CurrencyCode.usd,
        paymentMethod: PaymentMethod.cash,
        amountTendered: 5.0,
        zigRatePerUsd: 27.0,
        customerLeftChange: true,
        customerContact: 'Tinashe 0772123456',
      );
      expect(leftChangeSale, isNotNull);
      expect(leftChangeSale!.changeGiven, 0);
      expect(leftChangeSale.changeLeft, closeTo(1.5, 0.001));
      expect(leftChangeSale.customerContact, 'Tinashe 0772123456');
    });
  });

  group('CheckoutScreen', () {
    testWidgets('adds item to cart, takes payment, and shows receipt', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final groceryRepo = InMemoryGroceryRepository();
      final salesRepo = InMemorySalesRepository(groceryRepository: groceryRepo);
      final groceriesCubit = GroceriesCubit(repository: groceryRepo)..load();
      final checkoutCubit = CheckoutCubit(salesRepository: salesRepo);

      const profile = BusinessProfile(
        businessName: 'Kudzai Tuckshop',
        shopType: 'Tuckshop / Grocery',
        enabledModules: {BusinessModule.groceries},
        isSetupComplete: true,
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: groceriesCubit),
            BlocProvider.value(value: checkoutCubit),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: CheckoutScreen(profile: profile),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Switch to list view'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Switch to grid view'), findsOneWidget);

      await tester.tap(find.text('Mazoe Orange Crush 2L'));
      await tester.pumpAndSettle();

      expect(find.text('Current Sale (1)'), findsOneWidget);

      await tester.tap(find.text('Charge USD / ZiG'));
      await tester.pumpAndSettle();

      expect(find.text('Take Payment'), findsOneWidget);

      await tester.tap(find.text('Complete Sale'));
      await tester.pumpAndSettle();

      expect(find.text('Sale Complete'), findsOneWidget);
      expect(salesRepo.sales, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });
}
