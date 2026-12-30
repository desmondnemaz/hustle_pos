import 'package:flutter/material.dart';
import 'package:hustle_pos/core/printing/pos_pdf_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:intl/intl.dart';

/// Displays an itemized receipt after a sale completes.
class ReceiptDialog extends StatelessWidget {
  const ReceiptDialog({
    super.key,
    required this.sale,
    required this.profile,
    this.printer = const PdfReceiptPrinter(),
  });

  final CompletedSale sale;
  final BusinessProfile profile;
  final ReceiptPrinter printer;

  static Future<void> show(
    BuildContext context, {
    required CompletedSale sale,
    required BusinessProfile profile,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => ReceiptDialog(sale: sale, profile: profile),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final isUsd = sale.currency == CurrencyCode.usd;
    final totalText = isUsd
        ? '\$${sale.totalUsd.toStringAsFixed(2)}'
        : 'ZiG ${sale.totalZig.toStringAsFixed(0)}';
    final changeText = isUsd
        ? '\$${sale.changeGiven.toStringAsFixed(2)}'
        : 'ZiG ${sale.changeGiven.toStringAsFixed(0)}';

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.check_circle, color: posColors.success, size: 28),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Sale Complete',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: posColors.success,
                  ),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.businessName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${sale.receiptNumber} • ${DateFormat.yMMMd().add_jm().format(sale.createdAt.toLocal())}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              ...sale.items.map((item) {
                final lineValue = isUsd
                    ? '\$${item.lineTotalUsd.toStringAsFixed(2)}'
                    : 'ZiG ${item.lineTotalZig(sale.exchangeRate).toStringAsFixed(0)}';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.quantity.toStringAsFixed(0)}x ${item.name}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        lineValue,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.xs),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Paid via', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    sale.paymentMethod.label,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    totalText,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: posColors.success,
                        ),
                  ),
                ],
              ),
              if (sale.changeGiven > 0.005) ...[
                const SizedBox(height: AppSpacing.xxs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Change', style: Theme.of(context).textTheme.bodyMedium),
                    Text(
                      changeText,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ],
              if (sale.changeLeft > 0.005) ...[
                const SizedBox(height: AppSpacing.xxs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        sale.customerContact != null
                            ? 'Change left (${sale.customerContact})'
                            : 'Change left',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: posColors.warning,
                            ),
                      ),
                    ),
                    Text(
                      isUsd
                          ? '\$${sale.changeLeft.toStringAsFixed(2)}'
                          : 'ZiG ${sale.changeLeft.toStringAsFixed(0)}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: posColors.warning,
                          ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: posColors.info,
            foregroundColor: Colors.white,
          ),
          onPressed: () => printer.printReceipt(sale, profile),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('Print Receipt'),
        ),
      ],
    );
  }
}
