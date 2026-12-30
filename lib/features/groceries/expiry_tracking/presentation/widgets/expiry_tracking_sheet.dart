import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:intl/intl.dart';

/// Dedicated expiry tracking sheet for expired and expiring-soon grocery items.
class ExpiryTrackingSheet extends StatelessWidget {
  const ExpiryTrackingSheet({super.key});

  static Future<void> show(BuildContext context) {
    final cubit = context.read<GroceriesCubit>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const FractionallySizedBox(
          heightFactor: 0.75,
          child: ExpiryTrackingSheet(),
        ),
      ),
    );
  }

  Future<void> _writeOffAllExpired(BuildContext context, int count) async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Write Off Expired Stock',
      message:
          'Deduct remaining stock for all $count expired item(s) as spoilage?',
      confirmLabel: 'Write Off All',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final removed = await context.read<GroceriesCubit>().writeOffAllExpired();
    if (context.mounted) {
      PosFeedback.showSuccess(
        context,
        'Wrote off $removed expired item(s).',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocBuilder<GroceriesCubit, GroceriesState>(
      builder: (context, state) {
        final expired =
            state.products.where((p) => p.isExpired && p.stockQty > 0).toList();
        final expiringSoon =
            state.products.where((p) => p.isExpiringSoon).toList();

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
                    child: Text(
                      'Expiry Tracking',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (expired.isNotEmpty)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: posColors.danger,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () =>
                          _writeOffAllExpired(context, expired.length),
                      child: Text('Write Off Expired (${expired.length})'),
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
                child: (expired.isEmpty && expiringSoon.isEmpty)
                    ? Center(
                        child: Text(
                          'No expired or expiring-soon items.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    : ListView(
                        children: [
                          if (expired.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xs,
                              ),
                              child: Text(
                                'Expired (${expired.length})',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: posColors.danger),
                              ),
                            ),
                            ...expired.map(
                              (p) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  Icons.warning_amber_rounded,
                                  color: posColors.danger,
                                ),
                                title: Text(p.name),
                                subtitle: Text(
                                  'Expired ${DateFormat.yMMMd().format(p.expiryDate!)} • ${p.stockQty.toStringAsFixed(0)} in stock',
                                ),
                              ),
                            ),
                          ],
                          if (expiringSoon.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xs,
                              ),
                              child: Text(
                                'Expiring Within 14 Days (${expiringSoon.length})',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: posColors.warning),
                              ),
                            ),
                            ...expiringSoon.map(
                              (p) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  Icons.event_outlined,
                                  color: posColors.warning,
                                ),
                                title: Text(p.name),
                                subtitle: Text(
                                  'Expires ${DateFormat.yMMMd().format(p.expiryDate!)} • ${p.stockQty.toStringAsFixed(0)} in stock',
                                ),
                              ),
                            ),
                          ],
                        ],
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
