import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

enum SalesHistoryStatus { initial, loading, loaded, failure }

class SalesHistoryState extends Equatable {
  const SalesHistoryState({
    this.status = SalesHistoryStatus.initial,
    this.sales = const [],
    this.selectedMethod,
    this.errorMessage,
  });

  final SalesHistoryStatus status;
  final List<CompletedSale> sales;
  final PaymentMethod? selectedMethod;
  final String? errorMessage;

  List<CompletedSale> get filteredSales {
    if (selectedMethod == null) return sales;
    return sales.where((s) => s.paymentMethod == selectedMethod).toList();
  }

  List<CompletedSale> get todaySales {
    final now = DateTime.now();
    return sales.where((s) {
      final local = s.createdAt.toLocal();
      return local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
    }).toList();
  }

  double get todayTotalUsd =>
      todaySales.fold(0.0, (sum, s) => sum + s.totalUsd);

  double get todayTotalZig =>
      todaySales.fold(0.0, (sum, s) => sum + s.totalZig);

  SalesHistoryState copyWith({
    SalesHistoryStatus? status,
    List<CompletedSale>? sales,
    PaymentMethod? selectedMethod,
    bool clearMethod = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SalesHistoryState(
      status: status ?? this.status,
      sales: sales ?? this.sales,
      selectedMethod:
          clearMethod ? null : (selectedMethod ?? this.selectedMethod),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [status, sales, selectedMethod, errorMessage];
}

/// Loads recent completed sales and computes daily totals.
class SalesHistoryCubit extends Cubit<SalesHistoryState> {
  SalesHistoryCubit({required this._salesRepository})
      : super(const SalesHistoryState());

  final SalesRepository _salesRepository;

  Future<void> load() async {
    emit(state.copyWith(status: SalesHistoryStatus.loading, clearError: true));
    try {
      final sales = await _salesRepository.loadRecentSales();
      emit(
        state.copyWith(
          status: SalesHistoryStatus.loaded,
          sales: sales,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: SalesHistoryStatus.failure,
          errorMessage: 'Failed to load sales history: $e',
        ),
      );
    }
  }

  void setPaymentFilter(PaymentMethod? method) {
    if (method == null || method == state.selectedMethod) {
      emit(state.copyWith(clearMethod: true));
    } else {
      emit(state.copyWith(selectedMethod: method));
    }
  }
}
