import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';

enum ExpensesStatus { initial, loading, loaded, failure }

class ExpensesState extends Equatable {
  const ExpensesState({
    this.status = ExpensesStatus.initial,
    this.expenses = const [],
    this.selectedCategory,
    this.errorMessage,
  });

  final ExpensesStatus status;
  final List<Expense> expenses;
  final String? selectedCategory;
  final String? errorMessage;

  List<Expense> get filteredExpenses {
    if (selectedCategory == null) return expenses;
    return expenses.where((e) => e.category == selectedCategory).toList();
  }

  double get todayTotalUsd {
    final now = DateTime.now();
    return expenses.where((e) {
      final local = e.createdAt.toLocal();
      return local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
    }).fold(0.0, (sum, e) => sum + e.amountUsd);
  }

  double get allTimeTotalUsd =>
      expenses.fold(0.0, (sum, e) => sum + e.amountUsd);

  ExpensesState copyWith({
    ExpensesStatus? status,
    List<Expense>? expenses,
    String? selectedCategory,
    bool clearCategory = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ExpensesState(
      status: status ?? this.status,
      expenses: expenses ?? this.expenses,
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        expenses,
        selectedCategory,
        errorMessage,
      ];
}
