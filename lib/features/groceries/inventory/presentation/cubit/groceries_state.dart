import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';

enum GroceriesStatus { initial, loading, loaded, failure }

enum GroceryStockFilter { all, lowStock, expiringSoon }

class GroceriesState extends Equatable {
  const GroceriesState({
    this.status = GroceriesStatus.initial,
    this.products = const [],
    this.searchQuery = '',
    this.selectedCategory,
    this.stockFilter = GroceryStockFilter.all,
    this.errorMessage,
  });

  final GroceriesStatus status;
  final List<GroceryProduct> products;
  final String searchQuery;
  final String? selectedCategory;
  final GroceryStockFilter stockFilter;
  final String? errorMessage;

  List<GroceryProduct> get filteredProducts {
    final query = searchQuery.trim().toLowerCase();
    return products.where((product) {
      if (selectedCategory != null && product.category != selectedCategory) {
        return false;
      }

      switch (stockFilter) {
        case GroceryStockFilter.all:
          break;
        case GroceryStockFilter.lowStock:
          if (!product.isLowStock && !product.isOutOfStock) return false;
        case GroceryStockFilter.expiringSoon:
          if (!product.isExpiringSoon && !product.isExpired) return false;
      }

      if (query.isEmpty) return true;
      return product.name.toLowerCase().contains(query) ||
          (product.sku?.toLowerCase().contains(query) ?? false) ||
          (product.barcode?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  int get lowStockCount =>
      products.where((p) => p.isLowStock || p.isOutOfStock).length;

  int get expiringCount =>
      products.where((p) => p.isExpiringSoon || p.isExpired).length;

  int get expiredCount =>
      products.where((p) => p.isExpired && p.stockQty > 0).length;

  List<String> get availableCategories {
    final set = <String>{...GroceryCategories.defaults};
    for (final product in products) {
      if (product.category.trim().isNotEmpty) {
        set.add(product.category.trim());
      }
    }
    return set.toList();
  }

  GroceriesState copyWith({
    GroceriesStatus? status,
    List<GroceryProduct>? products,
    String? searchQuery,
    String? selectedCategory,
    bool clearCategory = false,
    GroceryStockFilter? stockFilter,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GroceriesState(
      status: status ?? this.status,
      products: products ?? this.products,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      stockFilter: stockFilter ?? this.stockFilter,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        products,
        searchQuery,
        selectedCategory,
        stockFilter,
        errorMessage,
      ];
}
