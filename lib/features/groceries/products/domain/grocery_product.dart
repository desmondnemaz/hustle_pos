import 'package:equatable/equatable.dart';

/// Standard packaged goods / non-alcoholic beverage item for `groceries/`.
class GroceryProduct extends Equatable {
  const GroceryProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.priceUsd,
    this.costUsd = 0,
    this.stockQty = 0,
    this.lowStockThreshold = 5,
    this.sku,
    this.barcode,
    this.isFavorite = false,
    this.expiryDate,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String category;
  final double priceUsd;
  final double costUsd;
  final double stockQty;
  final double lowStockThreshold;
  final String? sku;
  final String? barcode;
  final bool isFavorite;
  final DateTime? expiryDate;
  final DateTime updatedAt;

  bool get isOutOfStock => stockQty <= 0;

  bool get isLowStock => stockQty > 0 && stockQty <= lowStockThreshold;

  bool get isExpired {
    final expiry = expiryDate;
    if (expiry == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(expiry.year, expiry.month, expiry.day).isBefore(today);
  }

  bool get isExpiringSoon {
    final expiry = expiryDate;
    if (expiry == null || isExpired) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = DateTime(expiry.year, expiry.month, expiry.day)
        .difference(today)
        .inDays;
    return diff >= 0 && diff <= 14;
  }

  double priceZig(double zigRatePerUsd) => priceUsd * zigRatePerUsd;

  double get marginUsd => priceUsd - costUsd;

  double get marginPercent =>
      priceUsd > 0 ? ((priceUsd - costUsd) / priceUsd) * 100 : 0;

  GroceryProduct copyWith({
    String? id,
    String? name,
    String? category,
    double? priceUsd,
    double? costUsd,
    double? stockQty,
    double? lowStockThreshold,
    String? sku,
    String? barcode,
    bool? isFavorite,
    DateTime? expiryDate,
    bool clearExpiryDate = false,
    DateTime? updatedAt,
  }) {
    return GroceryProduct(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      priceUsd: priceUsd ?? this.priceUsd,
      costUsd: costUsd ?? this.costUsd,
      stockQty: stockQty ?? this.stockQty,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      isFavorite: isFavorite ?? this.isFavorite,
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        category,
        priceUsd,
        costUsd,
        stockQty,
        lowStockThreshold,
        sku,
        barcode,
        isFavorite,
        expiryDate,
        updatedAt,
      ];
}

/// Default grocery categories tailored to Zimbabwean tuckshops & mini-marts.
abstract final class GroceryCategories {
  static const List<String> defaults = [
    'Beverages',
    'Pantry',
    'Bread & Bakery',
    'Dairy',
    'Snacks',
    'Household',
    'Personal Care',
  ];
}

/// Non-sale stock deduction reasons tracked in `stock_movements`.
enum GroceryWithdrawalReason {
  ownerWithdrawal(
    movementType: 'owner_withdrawal',
    label: 'Owner / Personal Use',
  ),
  spoilage(
    movementType: 'spoilage',
    label: 'Expired / Damaged',
  ),
  internalUse(
    movementType: 'internal_use',
    label: 'Shop / Staff Use',
  ),
  adjustment(
    movementType: 'adjustment',
    label: 'Stock Shortage',
  );

  const GroceryWithdrawalReason({
    required this.movementType,
    required this.label,
  });

  final String movementType;
  final String label;
}

/// Audit entry from `stock_movements` for a single product.
class StockMovementEntry extends Equatable {
  const StockMovementEntry({
    required this.id,
    required this.productId,
    required this.movementType,
    required this.quantityDelta,
    this.reason,
    required this.createdAt,
  });

  final String id;
  final String productId;
  final String movementType;
  final double quantityDelta;
  final String? reason;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        productId,
        movementType,
        quantityDelta,
        reason,
        createdAt,
      ];
}
