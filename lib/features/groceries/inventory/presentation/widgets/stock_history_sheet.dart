import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:intl/intl.dart';

/// Modal bottom sheet displaying the `stock_movements` audit log for a product.
class StockHistorySheet extends StatelessWidget {
  const StockHistorySheet({
    super.key,
    required this.product,
  });

  final GroceryProduct product;

  static Future<void> show(
    BuildContext context, {
    required GroceryProduct product,
  }) {
    final cubit = context.read<GroceriesCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: FractionallySizedBox(
          heightFactor: 0.7,
          child: StockHistorySheet(product: product),
        ),
      ),
    );
  }

  String _movementLabel(String type) {
    return switch (type) {
      'sale' => 'Sale',
      'restock' => 'Restock',
      'owner_withdrawal' => 'Owner / Personal Use',
      'spoilage' => 'Expired / Damaged',
      'internal_use' => 'Shop / Staff Use',
      _ => 'Adjustment',
    };
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return SafeArea(
      top: false,
      child: Padding(
        padding: AppSpacing.pagePaddingMobile,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stock History',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${product.name} • ${product.stockQty.toStringAsFixed(0)} in stock',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          Expanded(
            child: FutureBuilder<List<StockMovementEntry>>(
              future:
                  context.read<GroceriesCubit>().loadMovements(product.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final entries = snapshot.data ?? const [];
                if (entries.isEmpty) {
                  return Center(
                    child: Text(
                      'No stock movements recorded yet.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isPositive = entry.quantityDelta >= 0;
                    final color =
                        isPositive ? posColors.success : posColors.danger;
                    final deltaText = isPositive
                        ? '+${entry.quantityDelta.toStringAsFixed(0)}'
                        : entry.quantityDelta.toStringAsFixed(0);

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isPositive
                              ? posColors.successContainer
                              : posColors.dangerContainer,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          deltaText,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(color: color),
                        ),
                      ),
                      title: Text(
                        _movementLabel(entry.movementType),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      subtitle: Text(
                        entry.reason != null && entry.reason!.isNotEmpty
                            ? '${entry.reason} • ${DateFormat.MMMd().add_jm().format(entry.createdAt.toLocal())}'
                            : DateFormat.MMMd()
                                .add_jm()
                                .format(entry.createdAt.toLocal()),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}
