import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/data/expenses_repository.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_state.dart';
import 'package:hustle_pos/features/expenses/presentation/screens/expenses_screen.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

void main() {
  group('SqliteExpensesRepository row mapping', () {
    test('round-trips Expense through toRow and fromRow', () {
      final expense = Expense(
        id: 'exp-1',
        category: 'Utilities / ZESA',
        description: 'ZESA Prepaid Tokens',
        currency: CurrencyCode.usd,
        amountUsd: 15.0,
        amountZig: 405.0,
        exchangeRate: 27.0,
        paymentMethod: PaymentMethod.mobileMoney,
        createdAt: DateTime.utc(2026, 12, 27, 10, 0),
      );

      final row = SqliteExpensesRepository.toRow(expense);
      final restored = SqliteExpensesRepository.fromRow(row);
      expect(restored, expense);
    });
  });

  group('ExpensesCubit', () {
    test('adds, filters, and deletes expenses', () async {
      final cubit = ExpensesCubit(repository: InMemoryExpensesRepository());
      await cubit.load();
      expect(cubit.state.status, ExpensesStatus.loaded);

      await cubit.addExpense(
        category: 'Transport',
        description: 'Stock delivery kombi',
        currency: CurrencyCode.usd,
        amount: 5.0,
        zigRatePerUsd: 27.0,
        paymentMethod: PaymentMethod.cash,
      );

      expect(cubit.state.expenses, hasLength(1));
      expect(cubit.state.todayTotalUsd, 5.0);

      cubit.setCategoryFilter('Rent');
      expect(cubit.state.filteredExpenses, isEmpty);

      cubit.setCategoryFilter(null);
      expect(cubit.state.filteredExpenses, hasLength(1));

      await cubit.deleteExpense(cubit.state.expenses.first.id);
      expect(cubit.state.expenses, isEmpty);
    });
  });

  group('ExpensesScreen', () {
    testWidgets('renders and opens Add Expense dialog cleanly', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final cubit = ExpensesCubit(repository: InMemoryExpensesRepository())
        ..load();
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
            home: const Scaffold(body: ExpensesScreen(profile: profile)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Expense'));
      await tester.pumpAndSettle();

      expect(find.text('Record Expense'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
