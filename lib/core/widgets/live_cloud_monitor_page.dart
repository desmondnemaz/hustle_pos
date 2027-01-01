import 'package:flutter/material.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:intl/intl.dart';

/// Read-only remote owner dashboard streaming live sales, expenses, and stock
/// from Supabase for any of the owner's approved shops without touching the
/// viewer device's local SQLite database.
class LiveCloudMonitorPage extends StatefulWidget {
  const LiveCloudMonitorPage({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const LiveCloudMonitorPage(),
      ),
    );
  }

  @override
  State<LiveCloudMonitorPage> createState() => _LiveCloudMonitorPageState();
}

class _LiveCloudMonitorPageState extends State<LiveCloudMonitorPage> {
  bool _loading = true;
  String? _error;
  List<CloudShopRecord> _shops = const [];
  CloudShopRecord? _selectedShop;
  CloudMonitorSnapshot _snapshot = const CloudMonitorSnapshot();

  @override
  void initState() {
    super.initState();
    _loadMonitor();
  }

  Future<void> _loadMonitor({String? selectShopId}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (!SupabaseService.instance.isReady ||
          SupabaseService.instance.currentUser == null) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Sign in to your Shop Account first to view live cloud data.';
        });
        return;
      }

      final shops = await CloudSyncService.instance.listOwnedShops();
      if (shops.isEmpty) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _shops = const [];
          _selectedShop = null;
          _error = 'No shops found for this account yet.';
        });
        return;
      }

      final preferredId =
          selectShopId ?? await CloudSyncService.instance.getSelectedShopId();
      final active = shops.firstWhere(
        (s) => s.id == preferredId,
        orElse: () => shops.first,
      );

      final snapshot =
          await CloudSyncService.instance.fetchCloudMonitorSnapshot(active.id);

      if (!mounted) return;
      setState(() {
        _shops = shops;
        _selectedShop = active;
        _snapshot = snapshot;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = SupabaseService.friendlyError(e);
      });
    }
  }

  bool _isToday(String? iso) {
    if (iso == null) return false;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return false;
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  Future<void> _showSaleItemsDialog(Map<String, dynamic> sale) async {
    final saleId = sale['id'] as String?;
    var items = saleId != null
        ? (_snapshot.saleItemsBySaleId[saleId] ?? const <Map<String, dynamic>>[])
        : const <Map<String, dynamic>>[];

    if (items.isEmpty && saleId != null && _selectedShop != null) {
      try {
        final fresh = await CloudSyncService.instance
            .fetchCloudMonitorSnapshot(_selectedShop!.id);
        if (mounted) {
          setState(() => _snapshot = fresh);
          items = fresh.saleItemsBySaleId[saleId] ?? const [];
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final theme = Theme.of(context);
    final posColors = context.posColors;
    final created = DateTime.tryParse(sale['created_at'] as String? ?? '')
        ?.toLocal();
    final totalUsd = (sale['total_usd'] as num?)?.toDouble() ?? 0;
    final changeLeft = (sale['change_left'] as num?)?.toDouble() ?? 0;
    final customerContact = sale['customer_contact'] as String?;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          'Receipt ${sale['receipt_number'] ?? ''}',
          style: Theme.of(dialogCtx).textTheme.titleLarge,
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${sale['payment_method'] ?? ''} • '
                  '${created != null ? DateFormat('MMM d, y HH:mm').format(created) : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Divider(),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: Text('No line items recorded for this receipt.'),
                  )
                else
                  ...items.map((item) {
                    final qty = (item['quantity'] as num?)?.toDouble() ?? 0;
                    final lineUsd =
                        (item['line_total_usd'] as num?)?.toDouble() ?? 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${qty.toStringAsFixed(qty % 1 == 0 ? 0 : 2)}x ${item['product_name'] ?? ''}',
                            ),
                          ),
                          Text('\$${lineUsd.toStringAsFixed(2)}'),
                        ],
                      ),
                    );
                  }),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total', style: theme.textTheme.titleMedium),
                    Text(
                      '\$${totalUsd.toStringAsFixed(2)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: posColors.usdColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (changeLeft > 0) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Customer left change: \$${changeLeft.toStringAsFixed(2)}'
                    '${customerContact != null && customerContact.isNotEmpty ? ' ($customerContact)' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: posColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            style: AppTheme.cancelButtonStyle(dialogCtx),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Live ',
                      style: theme.textTheme.titleLarge,
                    ),
                    TextSpan(
                      text: 'Monitor',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: posColors.successContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'LIVE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: posColors.success,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading
                  ? null
                  : () => _loadMonitor(selectShopId: _selectedShop?.id),
              icon: const Icon(Icons.refresh_rounded),
            ),
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: posColors.danger),
              ),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Sales'),
              Tab(text: 'Expenses'),
              Tab(text: 'Stock'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null || _selectedShop == null
                      ? Padding(
                          padding: context.responsivePagePadding,
                          child: PosErrorBanner(
                            message: _error ?? 'No shop selected.',
                          ),
                        )
                      : _buildBody(context, _selectedShop!),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CloudShopRecord shop) {
    final posColors = context.posColors;

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: CloudSyncService.instance.watchShopSales(shop.id),
      initialData: _snapshot.sales,
      builder: (context, snapshot) {
        final liveSales = snapshot.data ?? _snapshot.sales;
        final todaySales =
            liveSales.where((s) => _isToday(s['created_at'] as String?));
        final todaySalesUsd = todaySales.fold<double>(
          0,
          (sum, s) => sum + ((s['total_usd'] as num?)?.toDouble() ?? 0),
        );
        final todayExpensesUsd = _snapshot.expenses
            .where((e) => _isToday(e['created_at'] as String?))
            .fold<double>(
              0,
              (sum, e) => sum + ((e['amount_usd'] as num?)?.toDouble() ?? 0),
            );
        final lowStockCount = _snapshot.products.where((p) {
          final qty = (p['stock_qty'] as num?)?.toDouble() ?? 0;
          final reorder = (p['reorder_level'] as num?)?.toDouble() ?? 5;
          return qty <= reorder;
        }).length;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_shops.length > 1) ...[
                    DropdownButtonFormField<String>(
                      initialValue: shop.id,
                      decoration: const InputDecoration(
                        labelText: 'Viewing Shop',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      items: _shops
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(
                                '${s.businessName} (${s.entitlementLabel})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (id) {
                        if (id != null && id != shop.id) {
                          _loadMonitor(selectShopId: id);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 680 ? 4 : 2;
                      const gap = AppSpacing.sm;
                      final w = (constraints.maxWidth - (cols - 1) * gap) / cols;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          _MonitorKpi(
                            width: w,
                            label: "Today's Sales",
                            value: '\$${todaySalesUsd.toStringAsFixed(2)}',
                            color: posColors.usdColor,
                            bgColor: posColors.successContainer,
                          ),
                          _MonitorKpi(
                            width: w,
                            label: 'Transactions',
                            value: '${todaySales.length}',
                            color: posColors.info,
                            bgColor: posColors.infoContainer,
                          ),
                          _MonitorKpi(
                            width: w,
                            label: "Today's Expenses",
                            value: '\$${todayExpensesUsd.toStringAsFixed(2)}',
                            color: posColors.danger,
                            bgColor: posColors.dangerContainer,
                          ),
                          _MonitorKpi(
                            width: w,
                            label: 'Low Stock',
                            value: '$lowStockCount',
                            color: lowStockCount > 0
                                ? posColors.warning
                                : posColors.success,
                            bgColor: lowStockCount > 0
                                ? posColors.warningContainer
                                : posColors.successContainer,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildSalesList(context, liveSales),
                  _buildExpensesList(context, _snapshot.expenses),
                  _buildProductsList(context, _snapshot.products),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSalesList(
    BuildContext context,
    List<Map<String, dynamic>> sales,
  ) {
    final posColors = context.posColors;
    if (sales.isEmpty) {
      return const Center(child: Text('No synced sales yet for this shop.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: sales.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final sale = sales[index];
        final created = DateTime.tryParse(sale['created_at'] as String? ?? '')
            ?.toLocal();
        final totalUsd = (sale['total_usd'] as num?)?.toDouble() ?? 0;
        return Card(
          child: ListTile(
            onTap: () => _showSaleItemsDialog(sale),
            leading: Icon(Icons.receipt_long_outlined, color: posColors.success),
            title: Text(sale['receipt_number'] as String? ?? 'Sale'),
            subtitle: Text(
              '${sale['payment_method'] ?? ''} • '
              '${created != null ? DateFormat('MMM d, HH:mm').format(created) : ''}',
            ),
            trailing: Text(
              '\$${totalUsd.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: posColors.usdColor,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpensesList(
    BuildContext context,
    List<Map<String, dynamic>> expenses,
  ) {
    final posColors = context.posColors;
    if (expenses.isEmpty) {
      return const Center(child: Text('No synced expenses yet for this shop.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: expenses.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final exp = expenses[index];
        final created = DateTime.tryParse(exp['created_at'] as String? ?? '')
            ?.toLocal();
        final amountUsd = (exp['amount_usd'] as num?)?.toDouble() ?? 0;
        return Card(
          child: ListTile(
            leading: Icon(
              Icons.account_balance_wallet_outlined,
              color: posColors.danger,
            ),
            title: Text(exp['description'] as String? ?? 'Expense'),
            subtitle: Text(
              '${exp['category'] ?? ''} • '
              '${created != null ? DateFormat('MMM d, HH:mm').format(created) : ''}',
            ),
            trailing: Text(
              '-\$${amountUsd.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: posColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProductsList(
    BuildContext context,
    List<Map<String, dynamic>> products,
  ) {
    final posColors = context.posColors;
    if (products.isEmpty) {
      return const Center(child: Text('No synced products yet for this shop.'));
    }
    final sorted = List<Map<String, dynamic>>.from(products)
      ..sort((a, b) {
        final qa = (a['stock_qty'] as num?)?.toDouble() ?? 0;
        final qb = (b['stock_qty'] as num?)?.toDouble() ?? 0;
        return qa.compareTo(qb);
      });

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: sorted.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final p = sorted[index];
        final qty = (p['stock_qty'] as num?)?.toDouble() ?? 0;
        final reorder = (p['reorder_level'] as num?)?.toDouble() ?? 5;
        final priceUsd = (p['price_usd'] as num?)?.toDouble() ?? 0;
        final isLow = qty <= reorder;
        return Card(
          child: ListTile(
            leading: Icon(
              isLow ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
              color: isLow ? posColors.warning : posColors.success,
            ),
            title: Text(p['name'] as String? ?? 'Product'),
            subtitle: Text(
              '${p['category'] ?? 'General'} • \$${priceUsd.toStringAsFixed(2)}',
            ),
            trailing: Text(
              '${qty.toStringAsFixed(qty % 1 == 0 ? 0 : 1)} left',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: isLow ? posColors.warning : posColors.success,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        );
      },
    );
  }
}

class _MonitorKpi extends StatelessWidget {
  const _MonitorKpi({
    required this.width,
    required this.label,
    required this.value,
    required this.color,
    required this.bgColor,
  });

  final double width;
  final String label;
  final String value;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}
