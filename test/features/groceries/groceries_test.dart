import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/printing/pos_pdf_service.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/screens/groceries_screen.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';

void main() {
  group('GroceryProduct', () {
    test('computes stock, expiry, and ZiG price helpers', () {
      final now = DateTime.now();
      final item = GroceryProduct(
        id: 'p1',
        name: 'Fresh Milk 1L',
        category: 'Dairy',
        priceUsd: 2.0,
        costUsd: 1.5,
        stockQty: 3,
        expiryDate: now.add(const Duration(days: 5)),
        updatedAt: now,
      );

      expect(item.isLowStock, isTrue);
      expect(item.isOutOfStock, isFalse);
      expect(item.isExpired, isFalse);
      expect(item.isExpiringSoon, isTrue);
      expect(item.priceZig(27.0), 54.0);
      expect(item.marginUsd, 0.5);
      expect(item.marginPercent, 25.0);
    });
  });

  group('SqliteGroceryRepository row mapping', () {
    test('round-trips GroceryProduct through toRow and fromRow', () {
      final product = GroceryProduct(
        id: 'g-10',
        name: 'Mazoe 2L',
        category: 'Beverages',
        priceUsd: 3.5,
        costUsd: 2.8,
        stockQty: 14,
        lowStockThreshold: 8,
        sku: 'MAZ-2L',
        barcode: '6001234567890',
        isFavorite: true,
        expiryDate: DateTime.utc(2027, 6, 15),
        updatedAt: DateTime.utc(2026, 12, 27),
      );

      final row = SqliteGroceryRepository.toRow(product);
      final restored = SqliteGroceryRepository.fromRow(row);

      expect(restored, product);
    });
  });

  group('GroceriesCubit', () {
    test('loads, filters, saves, and restocks products', () async {
      final repo = InMemoryGroceryRepository();
      final cubit = GroceriesCubit(repository: repo);
      await cubit.load();

      expect(cubit.state.status, GroceriesStatus.loaded);
      expect(cubit.state.products, isNotEmpty);

      cubit.setSearchQuery('Mazoe');
      expect(cubit.state.filteredProducts.length, 1);
      expect(cubit.state.filteredProducts.first.name, contains('Mazoe'));

      cubit.setSearchQuery('');
      cubit.setStockFilter(GroceryStockFilter.lowStock);
      expect(
        cubit.state.filteredProducts.every((p) => p.isLowStock || p.isOutOfStock),
        isTrue,
      );

      final firstId = cubit.state.products.first.id;
      final beforeQty = cubit.state.products.first.stockQty;
      await cubit.restockProduct(firstId, 5, newCostUsd: 2.90);
      final updated =
          cubit.state.products.firstWhere((p) => p.id == firstId);
      expect(updated.stockQty, beforeQty + 5);
      expect(updated.costUsd, 2.90);

      await cubit.withdrawStock(
        productId: firstId,
        qty: 2,
        reason: GroceryWithdrawalReason.ownerWithdrawal,
        notes: 'Taken home',
      );
      final afterWithdraw =
          cubit.state.products.firstWhere((p) => p.id == firstId);
      expect(afterWithdraw.stockQty, beforeQty + 3);

      final movements = await cubit.loadMovements(firstId);
      expect(movements, hasLength(2));

      // Custom category & delete
      await cubit.saveProduct(
        GroceryProduct(
          id: 'custom-1',
          name: 'NetOne \$1 Airtime',
          category: 'Airtime & Bundles',
          priceUsd: 1.0,
          stockQty: 20,
          expiryDate: DateTime.now().subtract(const Duration(days: 2)),
          updatedAt: DateTime.now(),
        ),
      );
      expect(cubit.state.availableCategories, contains('Airtime & Bundles'));

      final writtenOff = await cubit.writeOffAllExpired();
      expect(writtenOff, 1);

      await cubit.deleteProduct('custom-1');
      expect(cubit.state.products.any((p) => p.id == 'custom-1'), isFalse);
    });
  });

  group('GroceriesScreen', () {
    testWidgets('renders inventory and opens Add Item form page cleanly', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final cubit = GroceriesCubit(repository: InMemoryGroceryRepository())
        ..load();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: cubit,
            child: const Scaffold(
              body: GroceriesScreen(zigRatePerUsd: 27.0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mazoe Orange Crush 2L'), findsOneWidget);
      expect(find.text('Add Item'), findsOneWidget);

      await tester.tap(find.text('Add Item'));
      await tester.pumpAndSettle();

      expect(find.text('Add Grocery Item'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Bakers Inn Bread');
      await tester.enterText(find.byType(TextField).at(1), '1.10');
      await tester.tap(find.text('Add Item').last);
      await tester.pumpAndSettle();

      expect(find.text('Bakers Inn Bread'), findsOneWidget);

      final pdfBytes = await PosPdfService.buildProcurementListPdfBytes(
        products: cubit.state.filteredProducts,
        shopName: 'Kudzai Tuckshop',
        filterLabel: 'All',
      );
      expect(pdfBytes, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
