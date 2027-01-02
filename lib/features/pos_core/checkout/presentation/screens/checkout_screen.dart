import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/audio/pos_sound_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_state.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/cubit/checkout_state.dart';
import 'package:hustle_pos/features/pos_core/payments/presentation/widgets/payment_dialog.dart';
import 'package:hustle_pos/features/pos_core/receipts/presentation/widgets/receipt_dialog.dart';

/// Touchscreen-first POS checkout screen with tap-and-search, dual-currency
/// totals, interactive cart, and offline-first sale recording.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.profile,
  });

  final BusinessProfile profile;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isGridView = true;

  BusinessProfile get profile => widget.profile;

  @override
  void initState() {
    super.initState();
    PosSoundService.instance.ensureLoaded();
  }

  void _handleAddProduct(CheckoutCubit cubit, GroceryProduct product) {
    cubit.addProduct(product);
    PosSoundService.instance.playAddToCart();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openPayment(BuildContext context, CheckoutState cart) async {
    if (cart.isEmpty) return;

    final checkoutCubit = context.read<CheckoutCubit>();
    final groceriesCubit = context.read<GroceriesCubit>();

    final payment = await PaymentDialog.show(
      context,
      totalUsd: cart.totalUsd,
      zigRatePerUsd: profile.zigRatePerUsd,
      initialCurrency: profile.primaryCurrency,
    );
    if (payment == null || !context.mounted) return;

    final sale = await checkoutCubit.completeSale(
      currency: payment.currency,
      paymentMethod: payment.paymentMethod,
      amountTendered: payment.amountTendered,
      zigRatePerUsd: profile.zigRatePerUsd,
      customerLeftChange: payment.customerLeftChange,
      customerContact: payment.customerContact,
    );
    if (sale == null || !context.mounted) return;

    await groceriesCubit.load();
    if (!context.mounted) return;

    PosFeedback.showSuccess(
      context,
      'Sale ${sale.receiptNumber} recorded.',
    );
    await ReceiptDialog.show(context, sale: sale, profile: profile);
  }

  Future<void> _confirmClearCart(BuildContext context) async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Clear Cart',
      message: 'Remove all items from the current sale?',
      confirmLabel: 'Clear Cart',
      isDestructive: true,
    );
    if (confirmed && context.mounted) {
      context.read<CheckoutCubit>().clearCart();
    }
  }

  void _openMobileCartSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: FractionallySizedBox(
            heightFactor: 0.78,
            child: BlocProvider.value(
            value: context.read<CheckoutCubit>(),
            child: BlocProvider.value(
              value: context.read<GroceriesCubit>(),
              child: BlocBuilder<CheckoutCubit, CheckoutState>(
                builder: (innerContext, cartState) {
                  return _CartPanel(
                    profile: profile,
                    cartState: cartState,
                    onClear: () => _confirmClearCart(innerContext),
                    onCharge: () {
                      Navigator.of(sheetContext).pop();
                      _openPayment(context, cartState);
                    },
                  );
                },
              ),
            ),
          ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocListener<CheckoutCubit, CheckoutState>(
      listenWhen: (prev, curr) =>
          curr.errorMessage != null && curr.errorMessage != prev.errorMessage,
      listener: (context, state) {
        PosFeedback.showError(context, state.errorMessage!);
        context.read<CheckoutCubit>().clearError();
      },
      child: BlocBuilder<CheckoutCubit, CheckoutState>(
        builder: (context, cartState) {
          return PosAdaptiveSplitView(
            primary: BlocBuilder<GroceriesCubit, GroceriesState>(
              builder: (context, groceriesState) {
                final filtered = _filterProducts(
                  groceriesState.products,
                  cartState,
                );
                final checkoutCubit = context.read<CheckoutCubit>();

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = ResponsiveBreakpoints.productGridColumns(
                      constraints.maxWidth,
                    );
                    return Padding(
                      padding: context.responsivePagePadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _searchController,
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.search),
                                    hintText:
                                        'Search item name, SKU, or code to add...',
                                    suffixIcon: cartState.searchQuery.isNotEmpty
                                        ? IconButton(
                                            tooltip: 'Clear search',
                                            icon: const Icon(Icons.close),
                                            onPressed: () {
                                              _searchController.clear();
                                              checkoutCubit.setSearchQuery('');
                                            },
                                          )
                                        : null,
                                  ),
                                  onChanged: checkoutCubit.setSearchQuery,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              IconButton.outlined(
                                tooltip: _isGridView
                                    ? 'Switch to list view'
                                    : 'Switch to grid view',
                                onPressed: () => setState(
                                  () => _isGridView = !_isGridView,
                                ),
                                icon: Icon(
                                  _isGridView
                                      ? Icons.view_list_outlined
                                      : Icons.grid_view_outlined,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              ValueListenableBuilder<PosCartSound>(
                                valueListenable:
                                    PosSoundService.instance.selectedSound,
                                builder: (context, activeSound, _) {
                                  final soundOn =
                                      activeSound != PosCartSound.off;
                                  return PopupMenuButton<PosCartSound>(
                                    tooltip: 'Cart sound options',
                                    onSelected: (choice) =>
                                        PosSoundService.instance.selectSound(
                                      choice,
                                    ),
                                    itemBuilder: (ctx) => PosCartSound.values
                                        .map(
                                          (option) => CheckedPopupMenuItem(
                                            value: option,
                                            checked: option == activeSound,
                                            child: Text(option.label),
                                          ),
                                        )
                                        .toList(),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: soundOn
                                            ? posColors.successContainer
                                            : posColors.dangerContainer,
                                        border: Border.all(
                                          color: soundOn
                                              ? posColors.success
                                              : posColors.danger,
                                        ),
                                      ),
                                      child: Icon(
                                        soundOn
                                            ? Icons.volume_up_rounded
                                            : Icons.volume_off_rounded,
                                        size: 20,
                                        color: soundOn
                                            ? posColors.success
                                            : posColors.danger,
                                      ),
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
                                ChoiceChip(
                                  label: const Text('All'),
                                  selected: !cartState.favoritesOnly &&
                                      cartState.selectedCategory == null,
                                  onSelected: (_) => checkoutCubit.selectAll(),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                ChoiceChip(
                                  avatar: const Icon(Icons.star, size: 16),
                                  label: const Text('Favorites'),
                                  selected: cartState.favoritesOnly,
                                  onSelected: (_) =>
                                      checkoutCubit.selectFavorites(),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                ...GroceryCategories.defaults.map((category) {
                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      right: AppSpacing.xs,
                                    ),
                                    child: ChoiceChip(
                                      label: Text(category),
                                      selected: cartState.selectedCategory ==
                                          category,
                                      onSelected: (_) =>
                                          checkoutCubit.selectCategory(category),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Expanded(
                            child: filtered.isEmpty
                                ? Center(
                                    child: Text(
                                      'No items match your search.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                  )
                                : _isGridView
                                    ? GridView.builder(
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: columns,
                                          mainAxisSpacing: AppSpacing.sm,
                                          crossAxisSpacing: AppSpacing.sm,
                                          mainAxisExtent: 120,
                                        ),
                                        itemCount: filtered.length,
                                        itemBuilder: (context, index) {
                                          final product = filtered[index];
                                          final inCartQty =
                                              cartState.quantityFor(product.id);
                                          return _CheckoutProductTile(
                                            product: product,
                                            inCartQty: inCartQty,
                                            zigRatePerUsd:
                                                profile.zigRatePerUsd,
                                            onTap: () => _handleAddProduct(
                                              checkoutCubit,
                                              product,
                                            ),
                                          );
                                        },
                                      )
                                    : ListView.separated(
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(
                                          height: AppSpacing.xs,
                                        ),
                                        itemBuilder: (context, index) {
                                          final product = filtered[index];
                                          final inCartQty =
                                              cartState.quantityFor(product.id);
                                          return _CheckoutProductListRow(
                                            product: product,
                                            inCartQty: inCartQty,
                                            zigRatePerUsd:
                                                profile.zigRatePerUsd,
                                            onTap: () => _handleAddProduct(
                                              checkoutCubit,
                                              product,
                                            ),
                                          );
                                        },
                                      ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            secondary: _CartPanel(
              profile: profile,
              cartState: cartState,
              onClear: () => _confirmClearCart(context),
              onCharge: () => _openPayment(context, cartState),
            ),
            mobileBottomBar: Container(
              padding: AppSpacing.pagePaddingMobile,
              decoration: BoxDecoration(color: posColors.utilityBar),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: posColors.utilityBarForeground,
                          side: BorderSide(
                            color: posColors.utilityBarForeground
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        onPressed: () => _openMobileCartSheet(context),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Cart (${cartState.totalItemCount}) • \$${cartState.totalUsd.toStringAsFixed(2)}',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton(
                        onPressed: cartState.isEmpty
                            ? null
                            : () => _openPayment(context, cartState),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Charge'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<GroceryProduct> _filterProducts(
    List<GroceryProduct> products,
    CheckoutState cartState,
  ) {
    final query = cartState.searchQuery.trim().toLowerCase();
    return products.where((p) {
      if (cartState.favoritesOnly && !p.isFavorite) return false;
      if (cartState.selectedCategory != null &&
          p.category != cartState.selectedCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          (p.sku?.toLowerCase().contains(query) ?? false) ||
          (p.barcode?.toLowerCase().contains(query) ?? false);
    }).toList();
  }
}

class _CheckoutProductTile extends StatelessWidget {
  const _CheckoutProductTile({
    required this.product,
    required this.inCartQty,
    required this.zigRatePerUsd,
    required this.onTap,
  });

  final GroceryProduct product;
  final double inCartQty;
  final double zigRatePerUsd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected = inCartQty > 0;

    return Card(
      color: isSelected ? posColors.successContainer : colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(
          color: isSelected ? colorScheme.primary : colorScheme.outline,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      product.name,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isSelected)
                    Container(
                      margin: const EdgeInsets.only(left: AppSpacing.xxs),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Text(
                        '${inCartQty.toStringAsFixed(0)}x',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colorScheme.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                ],
              ),
              Text(
                product.isOutOfStock
                    ? 'Out of stock'
                    : '${product.stockQty.toStringAsFixed(0)} left',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: product.isOutOfStock
                          ? posColors.danger
                          : colorScheme.onSurfaceVariant,
                    ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '\$${product.priceUsd.toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: posColors.usdColor,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        'ZiG ${product.priceZig(zigRatePerUsd).toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: posColors.zigColor,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutProductListRow extends StatelessWidget {
  const _CheckoutProductListRow({
    required this.product,
    required this.inCartQty,
    required this.zigRatePerUsd,
    required this.onTap,
  });

  final GroceryProduct product;
  final double inCartQty;
  final double zigRatePerUsd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected = inCartQty > 0;

    return Card(
      color: isSelected ? posColors.successContainer : colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(
          color: isSelected ? colorScheme.primary : colorScheme.outline,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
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
                      product.isOutOfStock
                          ? '${product.category} • Out of stock'
                          : '${product.category} • ${product.stockQty.toStringAsFixed(0)} left',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: product.isOutOfStock
                                ? posColors.danger
                                : colorScheme.onSurfaceVariant,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    '${inCartQty.toStringAsFixed(0)}x',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '\$${product.priceUsd.toStringAsFixed(2)}',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: posColors.usdColor),
                  ),
                  Text(
                    'ZiG ${product.priceZig(zigRatePerUsd).toStringAsFixed(0)}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: posColors.zigColor),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartPanel extends StatelessWidget {
  const _CartPanel({
    required this.profile,
    required this.cartState,
    required this.onClear,
    required this.onCharge,
  });

  final BusinessProfile profile;
  final CheckoutState cartState;
  final VoidCallback onClear;
  final VoidCallback onCharge;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final cubit = context.read<CheckoutCubit>();
    final totalUsd = cartState.totalUsd;
    final totalZig = cartState.totalZig(profile.zigRatePerUsd);

    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: AppSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Current Sale (${cartState.totalItemCount})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (!cartState.isEmpty)
                OutlinedButton(
                  style: AppTheme.cancelButtonStyle(context).copyWith(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    ),
                  ),
                  onPressed: onClear,
                  child: const Text('Clear'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          Expanded(
            child: cartState.isEmpty
                ? const Center(
                    child: Text('Tap an item to add to cart'),
                  )
                : ListView.separated(
                    itemCount: cartState.items.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = cartState.items[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '\$${item.unitPriceUsd.toStringAsFixed(2)} each',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  cubit.decrementItem(item.productId),
                              icon: const Icon(Icons.remove_circle_outline),
                              visualDensity: VisualDensity.compact,
                            ),
                            Text(
                              item.quantity.toStringAsFixed(0),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            IconButton(
                              onPressed: () {
                                cubit.incrementItem(item.productId);
                                PosSoundService.instance.playAddToCart();
                              },
                              icon: const Icon(Icons.add_circle_outline),
                              visualDensity: VisualDensity.compact,
                            ),
                            SizedBox(
                              width: 58,
                              child: Text(
                                '\$${item.lineTotalUsd.toStringAsFixed(2)}',
                                textAlign: TextAlign.end,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(color: posColors.usdColor),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total USD', style: Theme.of(context).textTheme.titleMedium),
              Text(
                '\$${totalUsd.toStringAsFixed(2)}',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(color: posColors.usdColor),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total ZiG', style: Theme.of(context).textTheme.bodyMedium),
              Text(
                'ZiG ${totalZig.toStringAsFixed(0)}',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: posColors.zigColor),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: cartState.isEmpty || cartState.isSubmitting
                ? null
                : onCharge,
            child: const Text('Charge USD / ZiG'),
          ),
        ],
      ),
    );
  }
}
