import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/printing/pos_pdf_service.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/data/expenses_repository.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/reports/audit_trail/data/audit_trail_repository.dart';
import 'package:hustle_pos/features/reports/audit_trail/domain/audit_trail_entry.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/cubit/audit_trail_cubit.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/screens/audit_trail_screen.dart';

void main() {
  group('AuditTrailCubit & AuditTrailScreen', () {
    testWidgets('aggregates sales, expenses, and stock movements and filters', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final groceryRepo = InMemoryGroceryRepository();
      final salesRepo = InMemorySalesRepository(groceryRepository: groceryRepo);
      final expensesRepo = InMemoryExpensesRepository();

      await salesRepo.recordSale(
        CompletedSale(
          id: 's1',
          receiptNumber: 'HP-101010',
          items: const [
            CartItem(
              productId: 'groc-1',
              name: 'Mazoe Orange Crush 2L',
              category: 'Beverages',
              unitPriceUsd: 3.5,
              quantity: 2,
              maxStock: 18,
            ),
          ],
          currency: CurrencyCode.usd,
          totalUsd: 7.0,
          totalZig: 189.0,
          exchangeRate: 27.0,
          paymentMethod: PaymentMethod.cash,
          amountTendered: 10.0,
          changeGiven: 0,
          changeLeft: 3.0,
          customerContact: 'Tinashe 0772123456',
          createdAt: DateTime.now(),
        ),
      );

      await expensesRepo.addExpense(
        Expense(
          id: 'e1',
          category: 'Utilities / ZESA',
          description: 'ZESA Token',
          currency: CurrencyCode.usd,
          amountUsd: 10.0,
          amountZig: 270.0,
          exchangeRate: 27.0,
          paymentMethod: PaymentMethod.mobileMoney,
          createdAt: DateTime.now(),
        ),
      );

      final auditRepo = InMemoryAuditTrailRepository(
        salesRepository: salesRepo,
        expensesRepository: expensesRepo,
        groceryRepository: groceryRepo,
      );
      final cubit = AuditTrailCubit(repository: auditRepo)..load();

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: AuditTrailScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sale HP-101010'), findsOneWidget);
      expect(find.text('ZESA Token'), findsOneWidget);
      expect(find.text('Mazoe Orange Crush 2L (Sale)'), findsOneWidget);

      cubit.setFilter(AuditEventType.expense);
      await tester.pumpAndSettle();
      expect(find.text('ZESA Token'), findsOneWidget);
      expect(find.text('Sale HP-101010'), findsNothing);

      cubit.setFilter(null);
      cubit.setDatePreset(AuditDatePreset.today);
      await tester.pumpAndSettle();
      expect(find.text('Sale HP-101010'), findsOneWidget);

      // Verify PDF generation for both Audit Trail and Receipt
      final auditPdf = await PosPdfService.buildAuditTrailPdfBytes(
        entries: cubit.state.filteredEntries,
        shopName: 'Kudzai Tuckshop',
        dateFilterLabel: 'Today',
      );
      expect(auditPdf, isNotEmpty);

      final sales = await salesRepo.loadRecentSales();
      const profile = BusinessProfile(
        businessName: 'Kudzai Tuckshop',
        shopType: 'Tuckshop / Grocery',
        enabledModules: {BusinessModule.groceries},
        isSetupComplete: true,
      );
      final receiptPdf = await PosPdfService.buildReceiptPdfBytes(
        sales.first,
        profile,
      );
      expect(receiptPdf, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
