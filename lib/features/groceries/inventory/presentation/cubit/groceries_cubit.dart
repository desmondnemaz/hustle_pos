import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';

/// Manages grocery product catalog, stock restocks, and expiry tracking.
class GroceriesCubit extends Cubit<GroceriesState> {
  GroceriesCubit({
    required this._repository,
  }) : super(const GroceriesState());

  final GroceryRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: GroceriesStatus.loading, clearError: true));
    try {
      final products = await _repository.loadProducts();
      emit(
        state.copyWith(
          status: GroceriesStatus.loaded,
          products: products,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: GroceriesStatus.failure,
          errorMessage: 'Failed to load groceries: $e',
        ),
      );
    }
  }

  void setSearchQuery(String query) {
    emit(state.copyWith(searchQuery: query));
  }

  void setCategoryFilter(String? category) {
    if (category == null || category == state.selectedCategory) {
      emit(state.copyWith(clearCategory: true));
    } else {
      emit(state.copyWith(selectedCategory: category));
    }
  }

  void setStockFilter(GroceryStockFilter filter) {
    emit(state.copyWith(stockFilter: filter));
  }

  Future<void> saveProduct(GroceryProduct product) async {
    await _repository.saveProduct(product);
    final products = await _repository.loadProducts();
    emit(state.copyWith(status: GroceriesStatus.loaded, products: products));
  }

  Future<void> restockProduct(
    String productId,
    double addedQty, {
    double? newCostUsd,
  }) async {
    if (addedQty <= 0) return;
    await _repository.adjustStock(
      productId: productId,
      delta: addedQty,
      movementType: 'restock',
      reason: 'Manual restock',
      newCostUsd: newCostUsd,
    );
    final products = await _repository.loadProducts();
    emit(state.copyWith(status: GroceriesStatus.loaded, products: products));
  }

  Future<List<StockMovementEntry>> loadMovements(String productId) {
    return _repository.loadStockMovements(productId);
  }

  Future<int> writeOffAllExpired() async {
    final expired =
        state.products.where((p) => p.isExpired && p.stockQty > 0).toList();
    if (expired.isEmpty) return 0;

    for (final item in expired) {
      await _repository.adjustStock(
        productId: item.id,
        delta: -item.stockQty,
        movementType: GroceryWithdrawalReason.spoilage.movementType,
        reason: 'Batch expired write-off',
      );
    }
    final products = await _repository.loadProducts();
    emit(state.copyWith(status: GroceriesStatus.loaded, products: products));
    return expired.length;
  }

  Future<void> withdrawStock({
    required String productId,
    required double qty,
    required GroceryWithdrawalReason reason,
    String? notes,
  }) async {
    if (qty <= 0) return;
    final detail = (notes != null && notes.trim().isNotEmpty)
        ? '${reason.label}: ${notes.trim()}'
        : reason.label;
    await _repository.adjustStock(
      productId: productId,
      delta: -qty,
      movementType: reason.movementType,
      reason: detail,
    );
    final products = await _repository.loadProducts();
    emit(state.copyWith(status: GroceriesStatus.loaded, products: products));
  }

  Future<void> writeOffExpired(
    String productId,
    double qty, {
    String? reason,
  }) async {
    await withdrawStock(
      productId: productId,
      qty: qty,
      reason: GroceryWithdrawalReason.spoilage,
      notes: reason ?? 'Expired stock write-off',
    );
  }

  Future<void> deleteProduct(String productId) async {
    await _repository.deleteProduct(productId);
    final products = await _repository.loadProducts();
    emit(state.copyWith(status: GroceriesStatus.loaded, products: products));
  }
}
