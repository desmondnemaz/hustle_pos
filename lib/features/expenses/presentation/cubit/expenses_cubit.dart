import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/data/expenses_repository.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_state.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:uuid/uuid.dart';

/// Manages shop expenses and category filtering.
class ExpensesCubit extends Cubit<ExpensesState> {
  ExpensesCubit({required this._repository}) : super(const ExpensesState());

  static const Uuid _uuid = Uuid();

  final ExpensesRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: ExpensesStatus.loading, clearError: true));
    try {
      final expenses = await _repository.loadExpenses();
      emit(
        state.copyWith(
          status: ExpensesStatus.loaded,
          expenses: expenses,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: ExpensesStatus.failure,
          errorMessage: 'Failed to load expenses: $e',
        ),
      );
    }
  }

  void setCategoryFilter(String? category) {
    if (category == null || category == state.selectedCategory) {
      emit(state.copyWith(clearCategory: true));
    } else {
      emit(state.copyWith(selectedCategory: category));
    }
  }

  Future<void> addExpense({
    required String category,
    required String description,
    required CurrencyCode currency,
    required double amount,
    required double zigRatePerUsd,
    required PaymentMethod paymentMethod,
  }) async {
    final amountUsd =
        currency == CurrencyCode.usd ? amount : amount / zigRatePerUsd;
    final amountZig =
        currency == CurrencyCode.zig ? amount : amount * zigRatePerUsd;

    final expense = Expense(
      id: _uuid.v4(),
      category: category,
      description: description.trim(),
      currency: currency,
      amountUsd: amountUsd,
      amountZig: amountZig,
      exchangeRate: zigRatePerUsd,
      paymentMethod: paymentMethod,
      createdAt: DateTime.now(),
    );

    await _repository.addExpense(expense);
    final expenses = await _repository.loadExpenses();
    emit(state.copyWith(status: ExpensesStatus.loaded, expenses: expenses));
  }

  Future<void> deleteExpense(String id) async {
    await _repository.deleteExpense(id);
    final expenses = await _repository.loadExpenses();
    emit(state.copyWith(status: ExpensesStatus.loaded, expenses: expenses));
  }
}
