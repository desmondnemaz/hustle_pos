import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/printing/pos_pdf_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/reports/audit_trail/domain/audit_trail_entry.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/cubit/audit_trail_cubit.dart';
import 'package:intl/intl.dart';

/// Unified chronological audit log across sales, expenses, and stock movements.
class AuditTrailScreen extends StatefulWidget {
  const AuditTrailScreen({
    super.key,
    this.shopName = 'HustlePOS',
  });

  final String shopName;

  @override
  State<AuditTrailScreen> createState() => _AuditTrailScreenState();
}

class _AuditTrailScreenState extends State<AuditTrailScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  IconData _iconFor(AuditEventType type) {
    return switch (type) {
      AuditEventType.sale => Icons.point_of_sale_outlined,
      AuditEventType.expense => Icons.account_balance_wallet_outlined,
      AuditEventType.stockMovement => Icons.inventory_2_outlined,
    };
  }

  String _dateLabel(AuditTrailState state) {
    if (state.datePreset == AuditDatePreset.custom &&
        state.customDateRange != null) {
      final fmt = DateFormat.MMMd();
      return '${fmt.format(state.customDateRange!.start)} – ${fmt.format(state.customDateRange!.end)}';
    }
    return state.datePreset.label;
  }

  Future<void> _pickCustomDateRange(
    BuildContext context,
    AuditTrailCubit cubit,
    DateTimeRange? existing,
  ) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: existing ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
    );
    if (range != null) {
      cubit.setCustomDateRange(range);
    }
  }

  Future<void> _printAuditTrail(
    BuildContext context,
    AuditTrailState state,
    List<AuditTrailEntry> entries,
  ) async {
    if (entries.isEmpty) {
      PosFeedback.showError(context, 'No entries to print for this filter.');
      return;
    }
    await PosPdfService.printAuditTrail(
      entries: entries,
      shopName: widget.shopName,
      dateFilterLabel: _dateLabel(state),
      typeFilterLabel: state.selectedType?.label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocBuilder<AuditTrailCubit, AuditTrailState>(
      builder: (context, state) {
        final cubit = context.read<AuditTrailCubit>();
        final entries = state.filteredEntries;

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
                              text: 'Audit ',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            TextSpan(
                              text: 'Trail',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: posColors.info,
                        side: BorderSide(color: posColors.info),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                      ),
                      onPressed: () =>
                          _printAuditTrail(context, state, entries),
                      icon: const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                      ),
                      label: const Text('Print / PDF'),
                    ),
                    IconButton(
                      tooltip: 'Refresh audit trail',
                      onPressed: cubit.load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search receipt, item, expense, or customer...',
                    suffixIcon: state.searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchController.clear();
                              cubit.setSearchQuery('');
                            },
                          )
                        : null,
                  ),
                  onChanged: cubit.setSearchQuery,
                ),
                const SizedBox(height: AppSpacing.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text('All (${state.entries.length})'),
                        selected: state.selectedType == null,
                        onSelected: (_) => cubit.setFilter(null),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      ...AuditEventType.values.map((type) {
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xs),
                          child: ChoiceChip(
                            label: Text(type.label),
                            selected: state.selectedType == type,
                            onSelected: (_) => cubit.setFilter(type),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: AuditDatePreset.values.map((preset) {
                      final isSelected = state.datePreset == preset;
                      final label = preset == AuditDatePreset.custom &&
                              state.customDateRange != null
                          ? _dateLabel(state)
                          : preset.label;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: FilterChip(
                          avatar: preset == AuditDatePreset.custom
                              ? const Icon(Icons.date_range, size: 16)
                              : null,
                          label: Text(label),
                          selected: isSelected,
                          onSelected: (_) {
                            if (preset == AuditDatePreset.custom) {
                              _pickCustomDateRange(
                                context,
                                cubit,
                                state.customDateRange,
                              );
                            } else {
                              cubit.setDatePreset(preset);
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: state.status == AuditTrailStatus.loading
                      ? const Center(child: CircularProgressIndicator())
                      : entries.isEmpty
                          ? Center(
                              child: Text(
                                'No transactions recorded yet.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.lg,
                              ),
                              itemCount: entries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.xs),
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                final color = entry.type == AuditEventType.sale
                                    ? posColors.success
                                    : (entry.type == AuditEventType.expense
                                        ? posColors.danger
                                        : (entry.isPositive
                                            ? posColors.info
                                            : posColors.warning));
                                final bg = entry.type == AuditEventType.sale
                                    ? posColors.successContainer
                                    : (entry.type == AuditEventType.expense
                                        ? posColors.dangerContainer
                                        : (entry.isPositive
                                            ? posColors.infoContainer
                                            : posColors.warningContainer));

                                return Card(
                                  child: ListTile(
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: bg,
                                        borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusSm,
                                        ),
                                      ),
                                      child: Icon(
                                        _iconFor(entry.type),
                                        color: color,
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      entry.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${entry.subtitle} • ${DateFormat.MMMd().add_jm().format(entry.createdAt.toLocal())}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          entry.valueLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(color: color),
                                        ),
                                        Text(
                                          entry.syncStatus == 'synced'
                                              ? 'Synced'
                                              : 'Pending sync',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall,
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
