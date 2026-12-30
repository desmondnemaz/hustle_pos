import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/printing/pos_pdf_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/groceries/expiry_tracking/presentation/widgets/expiry_tracking_sheet.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/widgets/product_actions_sheet.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/widgets/stock_history_sheet.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:hustle_pos/features/groceries/products/presentation/screens/grocery_product_form_page.dart';
import 'package:intl/intl.dart';

/// Inventory, pricing, and expiry management view for the Groceries module.
class GroceriesScreen extends StatefulWidget {
  const GroceriesScreen({
    super.key,
    required this.zigRatePerUsd,
    this.shopName = 'HustlePOS',
  });

  final double zigRatePerUsd;
  final String shopName;

  @override
  State<GroceriesScreen> createState() => _GroceriesScreenState();
}

class _GroceriesScreenState extends State<GroceriesScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool? _tableViewOverride;

  double get zigRatePerUsd => widget.zigRatePerUsd;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openProductActions(
    BuildContext context,
    GroceryProduct product,
  ) async {
    final action = await ProductActionsSheet.show(
      context,
      product: product,
      zigRatePerUsd: zigRatePerUsd,
    );
    if (!context.mounted || action == null) return;

    switch (action) {
      case GroceryProductAction.restock:
        await _showRestockDialog(context, product);
      case GroceryProductAction.withdraw:
        await _showWithdrawDialog(context, product);
      case GroceryProductAction.history:
        await StockHistorySheet.show(context, product: product);
      case GroceryProductAction.edit:
        await _addOrEditProduct(context, existing: product);
    }
  }

  Future<void> _printProcurementList(
    BuildContext context,
    GroceriesState state,
    List<GroceryProduct> products,
  ) async {
    if (products.isEmpty) {
      PosFeedback.showError(context, 'No grocery items to print.');
      return;
    }
    final stockLabel = switch (state.stockFilter) {
      GroceryStockFilter.all => 'All',
      GroceryStockFilter.lowStock => 'Low Stock',
      GroceryStockFilter.expiringSoon => 'Expiring Soon',
    };
    final filterLabel = state.selectedCategory != null
        ? '$stockLabel • ${state.selectedCategory}'
        : stockLabel;

    await PosPdfService.printProcurementList(
      products: products,
      shopName: widget.shopName,
      filterLabel: filterLabel,
    );
  }

  Future<void> _addOrEditProduct(
    BuildContext context, {
    GroceryProduct? existing,
  }) async {
    final cubit = context.read<GroceriesCubit>();
    final message = await GroceryProductFormPage.show(
      context,
      existingProduct: existing,
      availableCategories: cubit.state.availableCategories,
      onSave: cubit.saveProduct,
      onDelete: cubit.deleteProduct,
    );
    if (!mounted || message == null) return;
    PosFeedback.showSuccess(this.context, message);
  }

  Future<void> _showRestockDialog(
    BuildContext context,
    GroceryProduct product,
  ) async {
    final cubit = context.read<GroceriesCubit>();
    final qtyController = TextEditingController(text: '10');
    final costController = TextEditingController(
      text: product.costUsd.toStringAsFixed(2),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Restock ${product.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current stock: ${product.stockQty.toStringAsFixed(0)} units',
                style: Theme.of(dialogContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Units Added',
                style: Theme.of(dialogContext).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: qtyController,
                keyboardType: TextInputType.number,
                autofocus: true,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Unit Buying Cost (USD)',
                style: Theme.of(dialogContext).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: costController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(prefixText: '\$ '),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              style: AppTheme.cancelButtonStyle(dialogContext),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Add Stock'),
            ),
          ],
        );
      },
    );
    final qty = double.tryParse(qtyController.text.trim()) ?? 0;
    final newCost = double.tryParse(costController.text.trim());
    qtyController.dispose();
    costController.dispose();
    if (confirmed == true && qty > 0) {
      await cubit.restockProduct(product.id, qty, newCostUsd: newCost);
      if (context.mounted) {
        PosFeedback.showSuccess(
          context,
          'Added ${qty.toStringAsFixed(0)} units to ${product.name}.',
        );
      }
    }
  }

  Future<void> _showWithdrawDialog(
    BuildContext context,
    GroceryProduct product,
  ) async {
    final cubit = context.read<GroceriesCubit>();
    final qtyController = TextEditingController(text: '1');
    final notesController = TextEditingController();
    var selectedReason = (product.isExpired || product.isExpiringSoon)
        ? GroceryWithdrawalReason.spoilage
        : GroceryWithdrawalReason.ownerWithdrawal;
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text('Withdraw ${product.name}'),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Available: ${product.stockQty.toStringAsFixed(0)} units',
                        style: Theme.of(dialogContext).textTheme.bodyMedium,
                      ),
                      if (error != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          error!,
                          style: Theme.of(dialogContext)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color:
                                    Theme.of(dialogContext).colorScheme.error,
                              ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Reason',
                        style: Theme.of(dialogContext).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: GroceryWithdrawalReason.values.map((reason) {
                          return ChoiceChip(
                            label: Text(reason.label),
                            selected: selectedReason == reason,
                            onSelected: (_) =>
                                setDialogState(() => selectedReason = reason),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Quantity to Deduct',
                        style: Theme.of(dialogContext).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      TextField(
                        controller: qtyController,
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Note (Optional)',
                        style: Theme.of(dialogContext).textTheme.labelLarge,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      TextField(
                        controller: notesController,
                        decoration: const InputDecoration(
                          hintText: 'e.g. Taken home, torn bag',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                OutlinedButton(
                  style: AppTheme.cancelButtonStyle(dialogContext),
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final parsed =
                        double.tryParse(qtyController.text.trim()) ?? 0;
                    if (parsed <= 0 || parsed > product.stockQty) {
                      setDialogState(() {
                        error =
                            'Enter a quantity between 1 and ${product.stockQty.toStringAsFixed(0)}.';
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        );
      },
    );

    final qty = double.tryParse(qtyController.text.trim()) ?? 0;
    final notes = notesController.text;
    qtyController.dispose();
    notesController.dispose();

    if (confirmed == true && qty > 0) {
      if (!context.mounted) return;
      final doubleChecked = await PosFeedback.confirm(
        context,
        title: 'Confirm Stock Withdrawal',
        message:
            'Deduct ${qty.toStringAsFixed(0)} unit(s) of ${product.name} as ${selectedReason.label}?',
        confirmLabel: 'Deduct Stock',
        isDestructive: true,
      );
      if (!doubleChecked) return;

      await cubit.withdrawStock(
        productId: product.id,
        qty: qty,
        reason: selectedReason,
        notes: notes,
      );
      if (!context.mounted) return;
      PosFeedback.showSuccess(
        context,
        'Deducted ${qty.toStringAsFixed(0)} unit(s) from ${product.name}.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocBuilder<GroceriesCubit, GroceriesState>(
      builder: (context, state) {
        final cubit = context.read<GroceriesCubit>();
        final products = state.filteredProducts;

        return ResponsiveMaxWidth(
          maxWidth: 1200,
          child: Padding(
            padding: context.responsivePagePadding,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Groceries ',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        TextSpan(
                          text: 'Inventory',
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
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: posColors.info,
                          side: BorderSide(color: posColors.info),
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () => _printProcurementList(
                          context,
                          state,
                          products,
                        ),
                        icon: const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 18,
                        ),
                        label: const Text('Print / PDF'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: posColors.danger,
                          side: BorderSide(color: posColors.danger),
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () => ExpiryTrackingSheet.show(context),
                        icon: const Icon(Icons.event_outlined, size: 18),
                        label: Text('Expiry (${state.expiringCount})'),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () => _addOrEditProduct(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Item'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: 'Search by product name, SKU, or barcode...',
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
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Builder(
                    builder: (context) {
                      final isTable = _tableViewOverride ?? !context.isMobile;
                      return IconButton.outlined(
                        tooltip: isTable
                            ? 'Switch to cards view'
                            : 'Switch to table view',
                        onPressed: () => setState(
                          () => _tableViewOverride = !isTable,
                        ),
                        icon: Icon(
                          isTable
                              ? Icons.view_agenda_outlined
                              : Icons.table_rows_outlined,
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: Text('All (${state.products.length})'),
                      selected: state.stockFilter == GroceryStockFilter.all,
                      onSelected: (_) =>
                          cubit.setStockFilter(GroceryStockFilter.all),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    FilterChip(
                      label: Text('Low Stock (${state.lowStockCount})'),
                      selected:
                          state.stockFilter == GroceryStockFilter.lowStock,
                      onSelected: (_) =>
                          cubit.setStockFilter(GroceryStockFilter.lowStock),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    FilterChip(
                      label: Text('Expiring Soon (${state.expiringCount})'),
                      selected:
                          state.stockFilter == GroceryStockFilter.expiringSoon,
                      onSelected: (_) =>
                          cubit.setStockFilter(GroceryStockFilter.expiringSoon),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    ...state.availableCategories.map((category) {
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(category),
                          selected: state.selectedCategory == category,
                          onSelected: (_) => cubit.setCategoryFilter(category),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: state.status == GroceriesStatus.loading
                    ? const Center(child: CircularProgressIndicator())
                    : products.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  state.products.isEmpty
                                      ? 'No grocery items yet.'
                                      : 'No grocery items match your filter.',
                                  style:
                                      Theme.of(context).textTheme.bodyMedium,
                                ),
                                if (state.products.isEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  FilledButton.icon(
                                    onPressed: () => _addOrEditProduct(context),
                                    icon: const Icon(Icons.add),
                                    label: const Text('Add First Item'),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : (_tableViewOverride ?? !context.isMobile)
                            ? _GroceryDataTable(
                                products: products,
                                zigRatePerUsd: zigRatePerUsd,
                                posColors: posColors,
                                onSelect: (product) =>
                                    _openProductActions(context, product),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.lg,
                                ),
                                itemCount: products.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: AppSpacing.xs),
                                itemBuilder: (context, index) {
                                  final product = products[index];
                                  return _GroceryProductCard(
                                    product: product,
                                    zigRatePerUsd: zigRatePerUsd,
                                    posColors: posColors,
                                    onTap: () =>
                                        _openProductActions(context, product),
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

class _GroceryDataTable extends StatelessWidget {
  const _GroceryDataTable({
    required this.products,
    required this.zigRatePerUsd,
    required this.posColors,
    required this.onSelect,
  });

  final List<GroceryProduct> products;
  final double zigRatePerUsd;
  final PosThemeExtension posColors;
  final ValueChanged<GroceryProduct> onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('Item')),
              DataColumn(label: Text('Stock'), numeric: true),
              DataColumn(label: Text('Price (USD / ZiG)')),
              DataColumn(label: Text('Margin'), numeric: true),
              DataColumn(label: Text('Expiry')),
            ],
            rows: products.map((product) {
              final stockColor = product.isOutOfStock
                  ? posColors.danger
                  : (product.isLowStock
                      ? posColors.warning
                      : posColors.success);
              final stockBg = product.isOutOfStock
                  ? posColors.dangerContainer
                  : (product.isLowStock
                      ? posColors.warningContainer
                      : posColors.successContainer);

              final expiry = product.expiryDate;
              final expiryText = expiry == null
                  ? '—'
                  : (product.isExpired
                      ? 'Expired'
                      : DateFormat.MMMd().format(expiry));

              return DataRow(
                onSelectChanged: (_) => onSelect(product),
                cells: [
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          product.category,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  DataCell(
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: stockBg,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Text(
                        product.stockQty.toStringAsFixed(0),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: stockColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      '\$${product.priceUsd.toStringAsFixed(2)} • ZiG ${product.priceZig(zigRatePerUsd).toStringAsFixed(0)}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: posColors.usdColor,
                          ),
                    ),
                  ),
                  DataCell(
                    Text(
                      product.costUsd > 0
                          ? '${product.marginPercent.toStringAsFixed(0)}%'
                          : '—',
                    ),
                  ),
                  DataCell(
                    Text(
                      expiryText,
                      style: TextStyle(
                        color: (product.isExpired || product.isExpiringSoon)
                            ? posColors.warning
                            : null,
                        fontWeight:
                            (product.isExpired || product.isExpiringSoon)
                                ? FontWeight.w700
                                : null,
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _GroceryProductCard extends StatelessWidget {
  const _GroceryProductCard({
    required this.product,
    required this.zigRatePerUsd,
    required this.posColors,
    required this.onTap,
  });

  final GroceryProduct product;
  final double zigRatePerUsd;
  final PosThemeExtension posColors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stockColor = product.isOutOfStock
        ? posColors.danger
        : (product.isLowStock ? posColors.warning : posColors.success);
    final stockBg = product.isOutOfStock
        ? posColors.dangerContainer
        : (product.isLowStock
            ? posColors.warningContainer
            : posColors.successContainer);

    final expiry = product.expiryDate;
    final expiryText = expiry == null
        ? null
        : (product.isExpired
            ? 'Expired'
            : 'Exp ${DateFormat.MMMd().format(expiry)}');

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product.category,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xxs,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: stockBg,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                          ),
                          child: Text(
                            product.isLowStock || product.isOutOfStock
                                ? '${product.stockQty.toStringAsFixed(0)} left (min ${product.lowStockThreshold.toStringAsFixed(0)})'
                                : '${product.stockQty.toStringAsFixed(0)} in stock',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: stockColor,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        if (expiryText != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (product.isExpired ||
                                      product.isExpiringSoon)
                                  ? posColors.warningContainer
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Text(
                              expiryText,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: (product.isExpired ||
                                            product.isExpiringSoon)
                                        ? posColors.warning
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '\$${product.priceUsd.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: posColors.usdColor,
                        ),
                  ),
                  Text(
                    'ZiG ${product.priceZig(zigRatePerUsd).toStringAsFixed(0)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: posColors.zigColor,
                        ),
                  ),
                  if (product.costUsd > 0)
                    Text(
                      'Margin ${product.marginPercent.toStringAsFixed(0)}%',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.xxs),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
