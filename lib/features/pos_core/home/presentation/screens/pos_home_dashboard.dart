import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_state.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:hustle_pos/features/pos_core/receipts/presentation/widgets/receipt_dialog.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:intl/intl.dart';

/// Landing homepage for HustlePOS showing daily metrics, recent sales,
/// and stock/expiry alerts without repeating the sidebar navigation.
class PosHomeDashboard extends StatelessWidget {
  const PosHomeDashboard({
    super.key,
    required this.profile,
    required this.onNavigate,
    required this.onEditModules,
  });

  final BusinessProfile profile;
  final ValueChanged<int> onNavigate;
  final VoidCallback onEditModules;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final hasGroceries =
        profile.enabledModules.contains(BusinessModule.groceries);

    return SingleChildScrollView(
      padding: context.responsivePagePadding,
      child: ResponsiveMaxWidth(
        maxWidth: 1100,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Shop ',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      TextSpan(
                        text: 'Home',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => onNavigate(1),
                icon: const Icon(Icons.point_of_sale),
                label: const Text('New Sale'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            "Today's Snapshot",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = ResponsiveBreakpoints.productGridColumns(
                constraints.maxWidth,
                minTileWidth: 200,
                minColumns: 2,
                maxColumns: 4,
              );
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: columns,
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                childAspectRatio: 1.9,
                children: [
                  BlocBuilder<SalesHistoryCubit, SalesHistoryState>(
                    builder: (context, salesState) {
                      return _SnapshotTile(
                        label: "Today's Sales",
                        value:
                            '\$${salesState.todayTotalUsd.toStringAsFixed(2)}',
                        color: posColors.usdColor,
                        onTap: () => onNavigate(3),
                      );
                    },
                  ),
                  BlocBuilder<ExpensesCubit, ExpensesState>(
                    builder: (context, expensesState) {
                      return _SnapshotTile(
                        label: "Today's Expenses",
                        value:
                            '\$${expensesState.todayTotalUsd.toStringAsFixed(2)}',
                        color: posColors.danger,
                        onTap: () => onNavigate(4),
                      );
                    },
                  ),
                  if (hasGroceries)
                    BlocBuilder<GroceriesCubit, GroceriesState>(
                      builder: (context, grocState) {
                        return _SnapshotTile(
                          label: 'Low Stock',
                          value: '${grocState.lowStockCount} item(s)',
                          color: grocState.lowStockCount > 0
                              ? posColors.warning
                              : posColors.success,
                          onTap: () => onNavigate(2),
                        );
                      },
                    ),
                  if (hasGroceries)
                    BlocBuilder<GroceriesCubit, GroceriesState>(
                      builder: (context, grocState) {
                        return _SnapshotTile(
                          label: 'Expiring Soon',
                          value: '${grocState.expiringCount} item(s)',
                          color: grocState.expiringCount > 0
                              ? posColors.warning
                              : posColors.success,
                          onTap: () => onNavigate(2),
                        );
                      },
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Sales',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextButton(
                onPressed: () => onNavigate(3),
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          BlocBuilder<SalesHistoryCubit, SalesHistoryState>(
            builder: (context, salesState) {
              final recent = salesState.sales.take(5).toList();
              if (recent.isEmpty) {
                return Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Row(
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Expanded(
                          child: Text('No sales yet today. Tap New Sale to begin.'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Card(
                child: Column(
                  children: [
                    for (var i = 0; i < recent.length; i++) ...[
                      if (i > 0) const Divider(),
                      ListTile(
                        onTap: () => ReceiptDialog.show(
                          context,
                          sale: recent[i],
                          profile: profile,
                        ),
                        leading: Icon(
                          recent[i].paymentMethod.icon,
                          color: posColors.success,
                        ),
                        title: Text(
                          recent[i].receiptNumber,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          '${recent[i].paymentMethod.label} • ${DateFormat.jm().format(recent[i].createdAt.toLocal())}',
                        ),
                        trailing: Text(
                          '\$${recent[i].totalUsd.toStringAsFixed(2)}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: posColors.usdColor),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          if (hasGroceries) ...[
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Stock & Expiry Alerts',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => onNavigate(2),
                  child: const Text('Manage'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            BlocBuilder<GroceriesCubit, GroceriesState>(
              builder: (context, grocState) {
                final alerts = grocState.products
                    .where(
                      (p) =>
                          p.isOutOfStock ||
                          p.isLowStock ||
                          p.isExpired ||
                          p.isExpiringSoon,
                    )
                    .take(5)
                    .toList();

                if (alerts.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Row(
                        children: [
                          Icon(Icons.check_circle, color: posColors.success),
                          const SizedBox(width: AppSpacing.sm),
                          const Expanded(
                            child: Text('All grocery stock levels look healthy.'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < alerts.length; i++) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          onTap: () => onNavigate(2),
                          leading: Icon(
                            alerts[i].isOutOfStock || alerts[i].isExpired
                                ? Icons.warning_amber_rounded
                                : Icons.inventory_2_outlined,
                            color: alerts[i].isOutOfStock || alerts[i].isExpired
                                ? posColors.danger
                                : posColors.warning,
                          ),
                          title: Text(
                            alerts[i].name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            alerts[i].isExpired
                                ? 'Expired • ${alerts[i].stockQty.toStringAsFixed(0)} in stock'
                                : alerts[i].isExpiringSoon
                                    ? 'Expiring soon • ${alerts[i].stockQty.toStringAsFixed(0)} in stock'
                                    : '${alerts[i].stockQty.toStringAsFixed(0)} left (min ${alerts[i].lowStockThreshold.toStringAsFixed(0)})',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _SnapshotTile extends StatelessWidget {
  const _SnapshotTile({
    required this.label,
    required this.value,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.xxs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
