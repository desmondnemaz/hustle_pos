import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/live_cloud_monitor_page.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:hustle_pos/features/pos_core/receipts/presentation/widgets/receipt_dialog.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:intl/intl.dart';

/// Displays daily sales totals, payment-method filters, and tap-to-view receipts.
class SalesHistoryScreen extends StatelessWidget {
  const SalesHistoryScreen({
    super.key,
    required this.profile,
  });

  final BusinessProfile profile;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocBuilder<SalesHistoryCubit, SalesHistoryState>(
      builder: (context, state) {
        final cubit = context.read<SalesHistoryCubit>();
        final sales = state.filteredSales;

        return ResponsiveMaxWidth(
          maxWidth: 1000,
          child: Padding(
            padding: context.responsivePagePadding,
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
                            text: 'Sales ',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          TextSpan(
                            text: 'History',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (SupabaseService.instance.isReady &&
                      SupabaseService.instance.currentUser != null)
                    TextButton.icon(
                      onPressed: () => LiveCloudMonitorPage.show(context),
                      icon: const Icon(Icons.cloud_done_outlined, size: 18),
                      label: const Text('Live Cloud'),
                    ),
                  IconButton(
                    tooltip: 'Refresh sales',
                    onPressed: cubit.load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _SummaryMetricCard(
                    label: "Today's Sales (USD)",
                    value: '\$${state.todayTotalUsd.toStringAsFixed(2)}',
                    color: posColors.usdColor,
                  ),
                  _SummaryMetricCard(
                    label: "Today's Sales (ZiG)",
                    value: 'ZiG ${state.todayTotalZig.toStringAsFixed(0)}',
                    color: posColors.zigColor,
                  ),
                  _SummaryMetricCard(
                    label: 'Transactions Today',
                    value: '${state.todaySales.length}',
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('All (${state.sales.length})'),
                      selected: state.selectedMethod == null,
                      onSelected: (_) => cubit.setPaymentFilter(null),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    ...PaymentMethod.values.map((method) {
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          avatar: Icon(method.icon, size: 16),
                          label: Text(method.label),
                          selected: state.selectedMethod == method,
                          onSelected: (_) => cubit.setPaymentFilter(method),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: state.status == SalesHistoryStatus.loading
                    ? const Center(child: CircularProgressIndicator())
                    : sales.isEmpty
                        ? Center(
                            child: Text(
                              'No sales recorded yet.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.lg,
                            ),
                            itemCount: sales.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.xs),
                            itemBuilder: (context, index) {
                              final sale = sales[index];
                              final itemCount = sale.items.fold<int>(
                                0,
                                (sum, i) => sum + i.quantity.round(),
                              );
                              return Card(
                                child: ListTile(
                                  onTap: () => ReceiptDialog.show(
                                    context,
                                    sale: sale,
                                    profile: profile,
                                  ),
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: posColors.successContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusSm,
                                      ),
                                    ),
                                    child: Icon(
                                      sale.paymentMethod.icon,
                                      color: posColors.success,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    '${sale.receiptNumber} • $itemCount item(s)',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  subtitle: Text(
                                    sale.changeLeft > 0.005
                                        ? '${sale.paymentMethod.label} • Change left: ${sale.currency.symbol} ${sale.currency == CurrencyCode.usd ? sale.changeLeft.toStringAsFixed(2) : sale.changeLeft.toStringAsFixed(0)}${sale.customerContact != null ? ' (${sale.customerContact})' : ''} • ${DateFormat.MMMd().add_jm().format(sale.createdAt.toLocal())}'
                                        : '${sale.paymentMethod.label} • ${DateFormat.MMMd().add_jm().format(sale.createdAt.toLocal())}',
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '\$${sale.totalUsd.toStringAsFixed(2)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: posColors.usdColor,
                                            ),
                                      ),
                                      Text(
                                        'ZiG ${sale.totalZig.toStringAsFixed(0)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: posColors.zigColor,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
