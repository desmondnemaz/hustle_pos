import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

/// Common expense categories for Zimbabwean small & informal businesses.
abstract final class ExpenseCategories {
  static const List<String> defaults = [
    'Stock Purchase',
    'Transport',
    'Rent',
    'Utilities / ZESA',
    'Wages',
    'Shop Supplies',
    'Other',
  ];
}

/// Recorded shop expense in USD or ZiG.
class Expense extends Equatable {
  const Expense({
    required this.id,
    required this.category,
    required this.description,
    required this.currency,
    required this.amountUsd,
    required this.amountZig,
    required this.exchangeRate,
    required this.paymentMethod,
    required this.createdAt,
  });

  final String id;
  final String category;
  final String description;
  final CurrencyCode currency;
  final double amountUsd;
  final double amountZig;
  final double exchangeRate;
  final PaymentMethod paymentMethod;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        category,
        description,
        currency,
        amountUsd,
        amountZig,
        exchangeRate,
        paymentMethod,
        createdAt,
      ];
}
