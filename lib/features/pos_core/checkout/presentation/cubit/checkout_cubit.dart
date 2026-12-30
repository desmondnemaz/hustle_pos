import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/cubit/checkout_state.dart';
import 'package:uuid/uuid.dart';

/// Manages quick-checkout search, cart operations, and offline sale recording.
class CheckoutCubit extends Cubit<CheckoutState> {
  CheckoutCubit({
    required this._salesRepository,
  }) : super(const CheckoutState());

  static const Uuid _uuid = Uuid();

  final SalesRepository _salesRepository;

  void setSearchQuery(String query) {
    emit(state.copyWith(searchQuery: query, clearError: true));
  }

  void selectAll() {
    emit(
      state.copyWith(
        clearCategory: true,
        favoritesOnly: false,
        clearError: true,
      ),
    );
  }

  void selectFavorites() {
    emit(
      state.copyWith(
        clearCategory: true,
        favoritesOnly: true,
        clearError: true,
      ),
    );
  }

  void selectCategory(String category) {
    emit(
      state.copyWith(
        selectedCategory: category,
        favoritesOnly: false,
        clearError: true,
      ),
    );
  }

  void addProduct(GroceryProduct product) {
    if (product.isOutOfStock) {
      emit(state.copyWith(errorMessage: '${product.name} is out of stock.'));
      return;
    }

    final existingIndex =
        state.items.indexWhere((item) => item.productId == product.id);
    if (existingIndex >= 0) {
      final existing = state.items[existingIndex];
      if (existing.quantity + 1 > product.stockQty) {
        emit(
          state.copyWith(
            errorMessage:
                'Only ${product.stockQty.toStringAsFixed(0)} ${product.name} available.',
          ),
        );
        return;
      }
      final updated = List<CartItem>.from(state.items);
      updated[existingIndex] = existing.copyWith(
        quantity: existing.quantity + 1,
        maxStock: product.stockQty,
      );
      emit(state.copyWith(items: updated, clearError: true));
      return;
    }

    final updated = List<CartItem>.from(state.items)
      ..add(
        CartItem(
          productId: product.id,
          name: product.name,
          category: product.category,
          unitPriceUsd: product.priceUsd,
          quantity: 1,
          maxStock: product.stockQty,
        ),
      );
    emit(state.copyWith(items: updated, clearError: true));
  }

  void incrementItem(String productId) {
    final index = state.items.indexWhere((i) => i.productId == productId);
    if (index < 0) return;

    final item = state.items[index];
    if (item.quantity + 1 > item.maxStock) {
      emit(
        state.copyWith(
          errorMessage:
              'Only ${item.maxStock.toStringAsFixed(0)} ${item.name} available.',
        ),
      );
      return;
    }

    final updated = List<CartItem>.from(state.items);
    updated[index] = item.copyWith(quantity: item.quantity + 1);
    emit(state.copyWith(items: updated, clearError: true));
  }

  void decrementItem(String productId) {
    final index = state.items.indexWhere((i) => i.productId == productId);
    if (index < 0) return;

    final item = state.items[index];
    final updated = List<CartItem>.from(state.items);
    if (item.quantity <= 1) {
      updated.removeAt(index);
    } else {
      updated[index] = item.copyWith(quantity: item.quantity - 1);
    }
    emit(state.copyWith(items: updated, clearError: true));
  }

  void removeItem(String productId) {
    final updated =
        state.items.where((i) => i.productId != productId).toList();
    emit(state.copyWith(items: updated, clearError: true));
  }

  void clearCart() {
    emit(state.copyWith(items: const [], clearError: true));
  }

  void clearError() {
    emit(state.copyWith(clearError: true));
  }

  Future<CompletedSale?> completeSale({
    required CurrencyCode currency,
    required PaymentMethod paymentMethod,
    required double amountTendered,
    required double zigRatePerUsd,
    bool customerLeftChange = false,
    String? customerContact,
  }) async {
    if (state.items.isEmpty) return null;

    final totalUsd = state.totalUsd;
    final totalZig = state.totalZig(zigRatePerUsd);
    final dueAmount = currency == CurrencyCode.usd ? totalUsd : totalZig;

    if (amountTendered + 0.001 < dueAmount) {
      emit(
        state.copyWith(
          errorMessage: 'Amount tendered is less than the total due.',
        ),
      );
      return null;
    }

    emit(state.copyWith(isSubmitting: true, clearError: true));

    final now = DateTime.now();
    final rawChange =
        (amountTendered - dueAmount).clamp(0.0, double.infinity);
    final leftChange = customerLeftChange && rawChange > 0.005;
    final changeGiven = leftChange ? 0.0 : rawChange;
    final changeLeft = leftChange ? rawChange : 0.0;
    final trimmedContact = customerContact?.trim();
    final receiptNumber =
        'HP-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';

    final sale = CompletedSale(
      id: _uuid.v4(),
      receiptNumber: receiptNumber,
      items: List<CartItem>.unmodifiable(state.items),
      currency: currency,
      totalUsd: totalUsd,
      totalZig: totalZig,
      exchangeRate: zigRatePerUsd,
      paymentMethod: paymentMethod,
      amountTendered: amountTendered,
      changeGiven: changeGiven,
      changeLeft: changeLeft,
      customerContact: (leftChange &&
              trimmedContact != null &&
              trimmedContact.isNotEmpty)
          ? trimmedContact
          : null,
      createdAt: now,
    );

    await _salesRepository.recordSale(sale);
    emit(
      state.copyWith(
        items: const [],
        isSubmitting: false,
        lastCompletedSale: sale,
        clearError: true,
      ),
    );
    return sale;
  }
}
