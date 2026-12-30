import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:intl/intl.dart';

enum GroceryProductAction { restock, withdraw, history, edit }

/// Clean action sheet opened when tapping any grocery row or card.
class ProductActionsSheet extends StatelessWidget {
  const ProductActionsSheet({
    super.key,
    required this.product,
    required this.zigRatePerUsd,
  });

  final GroceryProduct product;
  final double zigRatePerUsd;

  static Future<GroceryProductAction?> show(
    BuildContext context, {
    required GroceryProduct product,
    required double zigRatePerUsd,
  }) {
    return showModalBottomSheet<GroceryProductAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ProductActionsSheet(
        product: product,
        zigRatePerUsd: zigRatePerUsd,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final expiry = product.expiryDate;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${product.category} • ${product.stockQty.toStringAsFixed(0)} in stock • \$${product.priceUsd.toStringAsFixed(2)} (ZiG ${product.priceZig(zigRatePerUsd).toStringAsFixed(0)})',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (expiry != null)
                      Text(
                        product.isExpired
                            ? 'Expired ${DateFormat.yMMMd().format(expiry)}'
                            : 'Expires ${DateFormat.yMMMd().format(expiry)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: (product.isExpired ||
                                      product.isExpiringSoon)
                                  ? posColors.warning
                                  : null,
                            ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          ListTile(
            leading: Icon(Icons.add_box_outlined, color: posColors.success),
            title: const Text('Restock'),
            subtitle: const Text('Add units & update buying cost'),
            onTap: () =>
                Navigator.of(context).pop(GroceryProductAction.restock),
          ),
          ListTile(
            enabled: !product.isOutOfStock,
            leading: Icon(
              Icons.remove_circle_outline,
              color: product.isOutOfStock
                  ? Theme.of(context).disabledColor
                  : posColors.danger,
            ),
            title: const Text('Withdraw / Write-off'),
            subtitle: const Text('Owner use, spoilage, or shortage'),
            onTap: product.isOutOfStock
                ? null
                : () => Navigator.of(context)
                    .pop(GroceryProductAction.withdraw),
          ),
          ListTile(
            leading: Icon(Icons.history, color: posColors.info),
            title: const Text('Stock History'),
            subtitle: const Text('View sales, restocks & withdrawals'),
            onTap: () =>
                Navigator.of(context).pop(GroceryProductAction.history),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit / Delete Item'),
            subtitle: const Text('Update price, reorder level, or remove'),
            onTap: () => Navigator.of(context).pop(GroceryProductAction.edit),
          ),
        ],
      ),
      ),
    );
  }
}
