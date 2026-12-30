import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

/// Specialized business modules that can be enabled on top of `pos_core/`.
enum BusinessModule {
  groceries(
    id: 'groceries',
    title: 'Groceries',
    subtitle: 'Packaged goods, unit stock & expiry tracking',
    icon: Icons.shopping_basket_outlined,
  ),
  produce(
    id: 'produce',
    title: 'Fruits & Veg',
    subtitle: 'Weight-based sales, fresh stock & daily spoilage',
    icon: Icons.eco_outlined,
  ),
  butchery(
    id: 'butchery',
    title: 'Butchery',
    subtitle: 'Meat cuts, carcass batches, weighing & shrinkage',
    icon: Icons.set_meal_outlined,
  ),
  liquor(
    id: 'liquor',
    title: 'Liquor & Bottle Store',
    subtitle: 'Case-to-unit conversion, empties, deposits & breakage',
    icon: Icons.liquor_outlined,
  );

  const BusinessModule({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
}

/// Supported POS currencies for Zimbabwean trade.
enum CurrencyCode {
  usd(code: 'USD', symbol: '\$'),
  zig(code: 'ZiG', symbol: 'ZiG');

  const CurrencyCode({
    required this.code,
    required this.symbol,
  });

  final String code;
  final String symbol;
}

/// Persisted configuration for a single shop/tenant.
class BusinessProfile extends Equatable {
  const BusinessProfile({
    required this.businessName,
    required this.shopType,
    required this.enabledModules,
    this.primaryCurrency = CurrencyCode.usd,
    this.zigRatePerUsd = 27.0,
    this.isSetupComplete = false,
  });

  const BusinessProfile.initial()
      : businessName = '',
        shopType = 'Tuckshop / Grocery',
        enabledModules = const {BusinessModule.groceries},
        primaryCurrency = CurrencyCode.usd,
        zigRatePerUsd = 27.0,
        isSetupComplete = false;

  final String businessName;
  final String shopType;
  final Set<BusinessModule> enabledModules;
  final CurrencyCode primaryCurrency;
  final double zigRatePerUsd;
  final bool isSetupComplete;

  BusinessProfile copyWith({
    String? businessName,
    String? shopType,
    Set<BusinessModule>? enabledModules,
    CurrencyCode? primaryCurrency,
    double? zigRatePerUsd,
    bool? isSetupComplete,
  }) {
    return BusinessProfile(
      businessName: businessName ?? this.businessName,
      shopType: shopType ?? this.shopType,
      enabledModules: enabledModules ?? this.enabledModules,
      primaryCurrency: primaryCurrency ?? this.primaryCurrency,
      zigRatePerUsd: zigRatePerUsd ?? this.zigRatePerUsd,
      isSetupComplete: isSetupComplete ?? this.isSetupComplete,
    );
  }

  @override
  List<Object?> get props => [
        businessName,
        shopType,
        enabledModules,
        primaryCurrency,
        zigRatePerUsd,
        isSetupComplete,
      ];
}
