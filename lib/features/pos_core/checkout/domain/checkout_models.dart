import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';

/// Supported payment channels in Zimbabwean retail & informal trade.
enum PaymentMethod {
  cash(id: 'cash', label: 'Cash', icon: Icons.payments_outlined),
  mobileMoney(
    id: 'mobile_money',
    label: 'Mobile Money',
    icon: Icons.phone_android_outlined,
  ),
  bank(id: 'bank', label: 'Bank / Swipe', icon: Icons.credit_card_outlined);

  const PaymentMethod({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;
}

/// Line item inside the active POS cart.
class CartItem extends Equatable {
  const CartItem({
    required this.productId,
    required this.name,
    required this.category,
    required this.unitPriceUsd,
    required this.quantity,
    required this.maxStock,
  });

  final String productId;
  final String name;
  final String category;
  final double unitPriceUsd;
  final double quantity;
  final double maxStock;

  double get lineTotalUsd => unitPriceUsd * quantity;

  double lineTotalZig(double zigRatePerUsd) => lineTotalUsd * zigRatePerUsd;

  CartItem copyWith({
    double? quantity,
    double? maxStock,
  }) {
    return CartItem(
      productId: productId,
      name: name,
      category: category,
      unitPriceUsd: unitPriceUsd,
      quantity: quantity ?? this.quantity,
      maxStock: maxStock ?? this.maxStock,
    );
  }

  @override
  List<Object?> get props => [
        productId,
        name,
        category,
        unitPriceUsd,
        quantity,
        maxStock,
      ];
}

/// Completed sale persisted offline and queued for sync.
class CompletedSale extends Equatable {
  const CompletedSale({
    required this.id,
    required this.receiptNumber,
    required this.items,
    required this.currency,
    required this.totalUsd,
    required this.totalZig,
    required this.exchangeRate,
    required this.paymentMethod,
    required this.amountTendered,
    required this.changeGiven,
    this.changeLeft = 0,
    this.customerContact,
    required this.createdAt,
  });

  final String id;
  final String receiptNumber;
  final List<CartItem> items;
  final CurrencyCode currency;
  final double totalUsd;
  final double totalZig;
  final double exchangeRate;
  final PaymentMethod paymentMethod;
  final double amountTendered;
  final double changeGiven;
  final double changeLeft;
  final String? customerContact;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        receiptNumber,
        items,
        currency,
        totalUsd,
        totalZig,
        exchangeRate,
        paymentMethod,
        amountTendered,
        changeGiven,
        changeLeft,
        customerContact,
        createdAt,
      ];
}
