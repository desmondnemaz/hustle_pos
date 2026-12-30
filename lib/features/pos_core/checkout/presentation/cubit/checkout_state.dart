import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

enum CheckoutCategoryFilter { all, favorites }

class CheckoutState extends Equatable {
  const CheckoutState({
    this.items = const [],
    this.searchQuery = '',
    this.selectedCategory,
    this.favoritesOnly = false,
    this.isSubmitting = false,
    this.lastCompletedSale,
    this.errorMessage,
  });

  final List<CartItem> items;
  final String searchQuery;
  final String? selectedCategory;
  final bool favoritesOnly;
  final bool isSubmitting;
  final CompletedSale? lastCompletedSale;
  final String? errorMessage;

  double get totalUsd =>
      items.fold(0.0, (sum, item) => sum + item.lineTotalUsd);

  double totalZig(double zigRatePerUsd) => totalUsd * zigRatePerUsd;

  int get totalItemCount =>
      items.fold(0, (sum, item) => sum + item.quantity.round());

  bool get isEmpty => items.isEmpty;

  double quantityFor(String productId) {
    for (final item in items) {
      if (item.productId == productId) return item.quantity;
    }
    return 0;
  }

  CheckoutState copyWith({
    List<CartItem>? items,
    String? searchQuery,
    String? selectedCategory,
    bool clearCategory = false,
    bool? favoritesOnly,
    bool? isSubmitting,
    CompletedSale? lastCompletedSale,
    bool clearLastSale = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CheckoutState(
      items: items ?? this.items,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      lastCompletedSale:
          clearLastSale ? null : (lastCompletedSale ?? this.lastCompletedSale),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        items,
        searchQuery,
        selectedCategory,
        favoritesOnly,
        isSubmitting,
        lastCompletedSale,
        errorMessage,
      ];
}
