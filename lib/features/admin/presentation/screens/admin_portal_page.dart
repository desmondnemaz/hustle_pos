import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/password_reset_dialog.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:intl/intl.dart';

/// Platform Admin Portal for Codegraspers Technologies to manage shop tenants,
/// Pro subscriptions, fee waivers/exemptions, and account suspensions.
class AdminPortalPage extends StatefulWidget {
  const AdminPortalPage({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const AdminPortalPage(),
      ),
    );
  }

  @override
  State<AdminPortalPage> createState() => _AdminPortalPageState();
}

enum _ShopFilter { all, pending, pro, waived, free, rejected, suspended }

class _AdminPortalPageState extends State<AdminPortalPage> {
  bool _loading = true;
  bool _isAdmin = false;
  bool _busyAction = false;
  bool _authBusy = false;
  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _groupByOwner = false;
  String? _error;
  List<CloudShopRecord> _shops = const [];
  String _searchQuery = '';
  _ShopFilter _filter = _ShopFilter.all;
  final _searchCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPortal();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _adminSignIn() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (!SupabaseService.isValidEmail(email)) {
      setState(() {
        _error = 'Enter a valid admin email (e.g. admin@example.com).';
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _error = 'Password must be at least 6 characters.';
      });
      return;
    }
    setState(() {
      _authBusy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.adminSignIn(
        email: email,
        password: password,
      );
      if (!mounted) return;
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _adminRegister() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;
    if (!SupabaseService.isValidEmail(email)) {
      setState(() {
        _error = 'Enter a valid email address (e.g. admin@example.com).';
      });
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (password != confirm) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _authBusy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.adminSignUp(
        email: email,
        password: password,
      );
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        SupabaseService.instance.currentAdminUser != null
            ? 'Admin account created. Approve it in Supabase SQL Editor.'
            : 'Account created! Verify your email, then sign in here.',
      );
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _adminSignOut() async {
    setState(() {
      _authBusy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.adminSignOut();
      if (!mounted) return;
      await _loadPortal();
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _adminResetPassword() async {
    final reset = await PasswordResetDialog.show(
      context,
      initialEmail: _emailCtrl.text.trim(),
      useAdminClient: true,
    );
    if (reset && mounted) {
      await _loadPortal();
    }
  }

  Future<void> _loadPortal() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (!SupabaseService.instance.isReady) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _isAdmin = false;
          _error = 'Supabase cloud is not configured or initialized.';
        });
        return;
      }

      final isAdmin =
          await SupabaseService.instance.isAdminSessionAuthorized();
      if (!mounted) return;

      if (!isAdmin) {
        setState(() {
          _loading = false;
          _isAdmin = false;
        });
        return;
      }

      final rows = await SupabaseService.instance.adminClient
          .from('shops')
          .select()
          .order('created_at', ascending: false);

      final parsed = (rows as List<dynamic>)
          .map((e) => CloudShopRecord.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();

      if (!mounted) return;
      setState(() {
        _isAdmin = true;
        _shops = parsed;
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

  List<CloudShopRecord> get _filteredShops {
    final q = _searchQuery.trim().toLowerCase();
    return _shops.where((shop) {
      final matchesFilter = switch (_filter) {
        _ShopFilter.all => true,
        _ShopFilter.pending => !shop.isSuspended && shop.isPendingApproval,
        _ShopFilter.pro =>
          !shop.isSuspended && !shop.isWaived && shop.hasProAccess,
        _ShopFilter.waived => !shop.isSuspended && !shop.isRejected && shop.isWaived,
        _ShopFilter.free =>
          !shop.isSuspended &&
              shop.isApproved &&
              !shop.isWaived &&
              !shop.hasProAccess,
        _ShopFilter.rejected => !shop.isSuspended && shop.isRejected,
        _ShopFilter.suspended => shop.isSuspended,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return shop.businessName.toLowerCase().contains(q) ||
          shop.id.toLowerCase().contains(q) ||
          shop.ownerUserId.toLowerCase().contains(q) ||
          (shop.ownerName?.toLowerCase().contains(q) ?? false) ||
          (shop.ownerPhone?.toLowerCase().contains(q) ?? false) ||
          (shop.ownerEmail?.toLowerCase().contains(q) ?? false) ||
          (shop.registrationNotes?.toLowerCase().contains(q) ?? false) ||
          (shop.waiverReason?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Future<void> _updateShop(
    CloudShopRecord shop,
    Map<String, dynamic> updates,
    String successMessage,
  ) async {
    setState(() {
      _busyAction = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.adminClient
          .from('shops')
          .update(updates)
          .eq('id', shop.id);
      if (!mounted) return;
      PosFeedback.showSuccess(context, successMessage);
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      PosFeedback.showError(context, SupabaseService.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _busyAction = false);
      }
    }
  }

  Future<void> _activateOrExtendPro(CloudShopRecord shop) async {
    final baseDate = (shop.subscriptionExpiresAt != null &&
            shop.subscriptionExpiresAt!.isAfter(DateTime.now()))
        ? shop.subscriptionExpiresAt!
        : DateTime.now();
    final nextExpiry = baseDate.add(const Duration(days: 30)).toUtc();
    final formatted = DateFormat('MMM d, y').format(nextExpiry.toLocal());

    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Activate / Extend Pro',
      message:
          'Grant or extend Pro Cloud Sync for "${shop.businessName}" by 30 days (until $formatted)?',
      confirmLabel: 'Activate Pro (+30d)',
    );
    if (!confirmed || !mounted) return;

    await _updateShop(
      shop,
      {
        'plan': 'pro',
        'subscription_expires_at': nextExpiry.toIso8601String(),
        'is_suspended': false,
      },
      '${shop.businessName} Pro active until $formatted.',
    );
  }

  Future<void> _waiveFee(CloudShopRecord shop) async {
    final reasonCtrl = TextEditingController(
      text: shop.waiverReason ?? 'Founder / Shop Exemption',
    );
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          'Waive Subscription Fee',
          style: Theme.of(dialogCtx).textTheme.titleLarge,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Exempt "${shop.businessName}" from Pro subscription billing. They will have full Pro Cloud Sync access.',
              style: Theme.of(dialogCtx).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Waiver Reason',
                hintText: 'e.g. Owner shop, Beta partner, NGO',
              ),
              maxLength: 120,
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            style: AppTheme.cancelButtonStyle(dialogCtx),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = reasonCtrl.text.trim();
              Navigator.of(dialogCtx).pop(
                text.isEmpty ? 'Platform Admin Waiver' : text,
              );
            },
            child: const Text('Apply Waiver'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();

    if (reason == null || !mounted) return;

    await _updateShop(
      shop,
      {
        'is_waived': true,
        'waiver_reason': reason,
        'is_suspended': false,
      },
      'Fee waived for ${shop.businessName}.',
    );
  }

  Future<void> _setFree(CloudShopRecord shop) async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Downgrade to Free Plan',
      message:
          'Set "${shop.businessName}" back to the Free offline-only plan (clears Pro expiry and fee waiver)?',
      confirmLabel: 'Set Free',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    await _updateShop(
      shop,
      {
        'plan': 'free',
        'subscription_expires_at': null,
        'is_waived': false,
        'waiver_reason': null,
      },
      '${shop.businessName} set to Free plan.',
    );
  }

  Future<void> _approveShop(
    CloudShopRecord shop, {
    bool withPro = false,
  }) async {
    final nowUtc = DateTime.now().toUtc();
    final nextExpiry = nowUtc.add(const Duration(days: 30));
    final formatted = DateFormat('MMM d, y').format(nextExpiry.toLocal());

    final confirmed = await PosFeedback.confirm(
      context,
      title: withPro ? 'Approve Shop + Pro (+30d)' : 'Approve Shop (Free)',
      message: withPro
          ? 'Approve "${shop.businessName}" and activate Pro Cloud Sync until $formatted?'
          : 'Approve "${shop.businessName}" on the Free plan?',
      confirmLabel: withPro ? 'Approve + Pro' : 'Approve',
    );
    if (!confirmed || !mounted) return;

    await _updateShop(
      shop,
      {
        'approval_status': 'approved',
        'approved_at': nowUtc.toIso8601String(),
        'is_suspended': false,
        if (withPro) ...{
          'plan': 'pro',
          'subscription_expires_at': nextExpiry.toIso8601String(),
        },
      },
      withPro
          ? '${shop.businessName} approved with Pro until $formatted.'
          : '${shop.businessName} approved.',
    );
  }

  Future<void> _rejectShop(CloudShopRecord shop) async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Reject Registration',
      message:
          'Reject "${shop.businessName}"? Their local offline POS will still work, but Cloud Backup & Sync will remain disabled.',
      confirmLabel: 'Reject',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    await _updateShop(
      shop,
      {
        'approval_status': 'rejected',
      },
      '${shop.businessName} rejected.',
    );
  }

  Future<void> _toggleSuspend(CloudShopRecord shop) async {
    final suspending = !shop.isSuspended;
    final confirmed = await PosFeedback.confirm(
      context,
      title: suspending ? 'Suspend Shop Cloud Access' : 'Unsuspend Shop',
      message: suspending
          ? 'Suspend "${shop.businessName}" from Cloud Backup & Sync? Their local offline POS will keep working.'
          : 'Restore Cloud Backup & Sync access for "${shop.businessName}"?',
      confirmLabel: suspending ? 'Suspend' : 'Unsuspend',
      isDestructive: suspending,
    );
    if (!confirmed || !mounted) return;

    await _updateShop(
      shop,
      {'is_suspended': suspending},
      suspending
          ? '${shop.businessName} suspended.'
          : '${shop.businessName} unsuspended.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    final totalCount = _shops.length;
    final pendingCount =
        _shops.where((s) => !s.isSuspended && s.isPendingApproval).length;
    final proOrWaivedCount =
        _shops.where((s) => !s.isSuspended && s.hasProAccess).length;
    final freeCount = _shops
        .where((s) => !s.isSuspended && s.isApproved && !s.hasProAccess)
        .length;
    final suspendedCount = _shops.where((s) => s.isSuspended).length;

    return Scaffold(
      appBar: AppBar(
        title: RichText(
          text: TextSpan(
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
            children: [
              TextSpan(
                text: 'Admin ',
                style: TextStyle(color: colors.onSurface),
              ),
              TextSpan(
                text: 'Portal',
                style: TextStyle(color: colors.primary),
              ),
            ],
          ),
        ),
        actions: [
          if (_isAdmin) ...[
            IconButton(
              tooltip: 'Refresh Shops',
              onPressed: _loading || _busyAction ? null : _loadPortal,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: 'Sign Out',
              onPressed: _authBusy ? null : _adminSignOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(Icons.close_rounded, color: posColors.danger),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : !_isAdmin
                    ? _buildAdminAuthView(context)
                    : RefreshIndicator(
                        onRefresh: _loadPortal,
                        child: ListView(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: [
                            if (_error != null) ...[
                              PosErrorBanner(message: _error!),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Codegraspers Tenant & Billing Console',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                                if (pendingCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: posColors.warningContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$pendingCount awaiting approval',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: posColors.warning,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final columns =
                                    constraints.maxWidth >= 680 ? 4 : 2;
                                const spacing = AppSpacing.sm;
                                final cardWidth = (constraints.maxWidth -
                                        (columns - 1) * spacing) /
                                    columns;
                                return Wrap(
                                  spacing: spacing,
                                  runSpacing: spacing,
                                  children: [
                                    _SummaryMetricCard(
                                      width: cardWidth,
                                      icon: Icons.storefront_rounded,
                                      label: 'All Shops',
                                      value: '$totalCount',
                                      color: colors.onSurface,
                                      bgColor: colors.surface,
                                      borderColor: colors.outlineVariant,
                                      selected: _filter == _ShopFilter.all,
                                      onTap: () => setState(
                                        () => _filter = _ShopFilter.all,
                                      ),
                                    ),
                                    _SummaryMetricCard(
                                      width: cardWidth,
                                      icon: Icons.hourglass_top_rounded,
                                      label: 'Pending',
                                      value: '$pendingCount',
                                      color: posColors.warning,
                                      bgColor: posColors.warningContainer,
                                      selected: _filter == _ShopFilter.pending,
                                      onTap: () => setState(
                                        () => _filter = _ShopFilter.pending,
                                      ),
                                    ),
                                    _SummaryMetricCard(
                                      width: cardWidth,
                                      icon: Icons.workspace_premium_rounded,
                                      label: 'Pro / Waived',
                                      value: '$proOrWaivedCount',
                                      color: posColors.success,
                                      bgColor: posColors.successContainer,
                                      selected: _filter == _ShopFilter.pro,
                                      onTap: () => setState(
                                        () => _filter = _ShopFilter.pro,
                                      ),
                                    ),
                                    _SummaryMetricCard(
                                      width: cardWidth,
                                      icon: Icons.block_rounded,
                                      label: 'Suspended',
                                      value: '$suspendedCount',
                                      color: posColors.danger,
                                      bgColor: posColors.dangerContainer,
                                      selected:
                                          _filter == _ShopFilter.suspended,
                                      onTap: () => setState(
                                        () => _filter = _ShopFilter.suspended,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _searchCtrl,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search_rounded),
                                hintText: 'Search shops, owners, phone...',
                                suffixIcon: _searchQuery.isEmpty
                                    ? null
                                    : IconButton(
                                        icon: const Icon(Icons.clear_rounded),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _buildFilterChip('All', _ShopFilter.all),
                                  _buildFilterChip(
                                    'Pending ($pendingCount)',
                                    _ShopFilter.pending,
                                  ),
                                  _buildFilterChip('Pro', _ShopFilter.pro),
                                  _buildFilterChip('Waived', _ShopFilter.waived),
                                  _buildFilterChip(
                                    'Free ($freeCount)',
                                    _ShopFilter.free,
                                  ),
                                  _buildFilterChip(
                                      'Rejected', _ShopFilter.rejected),
                                  _buildFilterChip(
                                      'Suspended', _ShopFilter.suspended),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            SegmentedButton<bool>(
                              segments: [
                                ButtonSegment<bool>(
                                  value: false,
                                  icon: const Icon(Icons.storefront_outlined),
                                  label: Text('Shops (${_filteredShops.length})'),
                                ),
                                ButtonSegment<bool>(
                                  value: true,
                                  icon: const Icon(Icons.groups_outlined),
                                  label: Text(
                                    'Owners (${_groupShopsByOwner(_filteredShops).length})',
                                  ),
                                ),
                              ],
                              selected: {_groupByOwner},
                              onSelectionChanged: (s) =>
                                  setState(() => _groupByOwner = s.first),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            if (_filteredShops.isEmpty)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpacing.xl),
                                  child: Center(
                                    child: Text(
                                      'No shops match the current filter.',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else if (_groupByOwner)
                              ..._groupShopsByOwner(_filteredShops).map(
                                (group) => Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm),
                                  child: _OwnerAdminCard(
                                    group: group,
                                    busy: _busyAction,
                                    onApproveAllPending: () =>
                                        _approveAllPendingForOwner(group),
                                    onExtendAllPro: () =>
                                        _extendAllProForOwner(group),
                                    onCustomTrialAll: () =>
                                        _extendCustomTrialForOwner(group),
                                    buildShopCard: (shop) => _ShopAdminCard(
                                      shop: shop,
                                      busy: _busyAction,
                                      onApproveFree: () => _approveShop(shop),
                                      onApprovePro: () =>
                                          _approveShop(shop, withPro: true),
                                      onReject: () => _rejectShop(shop),
                                      onActivatePro: () =>
                                          _activateOrExtendPro(shop),
                                      onCustomTrial: () =>
                                          _grantCustomTrial(shop),
                                      onWaive: () => _waiveFee(shop),
                                      onSetFree: () => _setFree(shop),
                                      onToggleSuspend: () =>
                                          _toggleSuspend(shop),
                                    ),
                                  ),
                                ),
                              )
                            else
                              ..._filteredShops.map(
                                (shop) => Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm),
                                  child: _ShopAdminCard(
                                    shop: shop,
                                    busy: _busyAction,
                                    onApproveFree: () => _approveShop(shop),
                                    onApprovePro: () =>
                                        _approveShop(shop, withPro: true),
                                    onReject: () => _rejectShop(shop),
                                    onActivatePro: () =>
                                        _activateOrExtendPro(shop),
                                    onCustomTrial: () =>
                                        _grantCustomTrial(shop),
                                    onWaive: () => _waiveFee(shop),
                                    onSetFree: () => _setFree(shop),
                                    onToggleSuspend: () => _toggleSuspend(shop),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  List<_OwnerGroup> _groupShopsByOwner(List<CloudShopRecord> shops) {
    final grouped = <String, List<CloudShopRecord>>{};
    for (final shop in shops) {
      grouped.putIfAbsent(shop.ownerUserId, () => []).add(shop);
    }
    return grouped.entries.map((entry) {
      final list = entry.value;
      final firstWithContact = list.firstWhere(
        (s) =>
            (s.ownerName?.isNotEmpty ?? false) ||
            (s.ownerEmail?.isNotEmpty ?? false),
        orElse: () => list.first,
      );
      return _OwnerGroup(
        ownerUserId: entry.key,
        ownerName: firstWithContact.ownerName,
        ownerPhone: firstWithContact.ownerPhone,
        ownerEmail: firstWithContact.ownerEmail,
        shops: list,
      );
    }).toList();
  }

  Future<void> _approveAllPendingForOwner(_OwnerGroup group) async {
    final pending = group.shops.where((s) => s.isPendingApproval).toList();
    if (pending.isEmpty) return;
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Approve All Pending Shops',
      message:
          'Approve all ${pending.length} pending shop(s) for ${group.displayName}?',
      confirmLabel: 'Approve All (${pending.length})',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyAction = true);
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await SupabaseService.instance.adminClient
          .from('shops')
          .update({
            'approval_status': 'approved',
            'approved_at': nowIso,
            'is_suspended': false,
          })
          .inFilter('id', pending.map((s) => s.id).toList());
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        'Approved ${pending.length} shop(s) for ${group.displayName}.',
      );
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      PosFeedback.showError(context, SupabaseService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<int?> _promptTrialDays(String targetLabel) async {
    final daysCtrl = TextEditingController(text: '14');
    String? dialogError;
    final days = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            'Custom Trial / Pro Duration',
            style: Theme.of(dialogCtx).textTheme.titleLarge,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set how many days of Pro Cloud Sync to grant for $targetLabel:',
                  style: Theme.of(dialogCtx).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [7, 14, 30, 90, 365]
                      .map(
                        (d) => ActionChip(
                          label: Text(d == 365 ? '1 Year' : '$d days'),
                          onPressed: () {
                            daysCtrl.text = '$d';
                            setDialogState(() => dialogError = null);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: AppSpacing.md),
                if (dialogError != null) ...[
                  PosErrorBanner(message: dialogError!),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: daysCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Number of Days (1 - 3650)',
                    prefixIcon: Icon(Icons.timer_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              style: AppTheme.cancelButtonStyle(dialogCtx),
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(daysCtrl.text.trim());
                if (parsed == null || parsed < 1 || parsed > 3650) {
                  setDialogState(
                    () => dialogError = 'Enter between 1 and 3650 days.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(parsed);
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    daysCtrl.dispose();
    return days;
  }

  Future<void> _grantCustomTrial(CloudShopRecord shop) async {
    final days = await _promptTrialDays('"${shop.businessName}"');
    if (days == null || !mounted) return;

    final nowUtc = DateTime.now().toUtc();
    final baseDate = (shop.subscriptionExpiresAt != null &&
            shop.subscriptionExpiresAt!.isAfter(DateTime.now()))
        ? shop.subscriptionExpiresAt!.toUtc()
        : nowUtc;
    final nextExpiry = baseDate.add(Duration(days: days));
    final formatted = DateFormat('MMM d, y').format(nextExpiry.toLocal());

    await _updateShop(
      shop,
      {
        'approval_status': 'approved',
        if (shop.approvedAt == null) 'approved_at': nowUtc.toIso8601String(),
        'plan': 'pro',
        'subscription_expires_at': nextExpiry.toIso8601String(),
        'is_suspended': false,
      },
      '${shop.businessName}: +$days day(s) Pro until $formatted.',
    );
  }

  Future<void> _extendCustomTrialForOwner(_OwnerGroup group) async {
    final days = await _promptTrialDays(
      'all ${group.shops.length} shop(s) of ${group.displayName}',
    );
    if (days == null || !mounted) return;

    final nowUtc = DateTime.now().toUtc();
    final nextExpiry = nowUtc.add(Duration(days: days));
    final formatted = DateFormat('MMM d, y').format(nextExpiry.toLocal());

    setState(() => _busyAction = true);
    try {
      await SupabaseService.instance.adminClient
          .from('shops')
          .update({
            'approval_status': 'approved',
            'approved_at': nowUtc.toIso8601String(),
            'plan': 'pro',
            'subscription_expires_at': nextExpiry.toIso8601String(),
            'is_suspended': false,
          })
          .inFilter('id', group.shops.map((s) => s.id).toList());
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        'Granted $days day(s) Pro until $formatted for ${group.shops.length} shop(s).',
      );
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      PosFeedback.showError(context, SupabaseService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _extendAllProForOwner(_OwnerGroup group) async {
    final nextExpiry = DateTime.now().toUtc().add(const Duration(days: 30));
    final formatted = DateFormat('MMM d, y').format(nextExpiry.toLocal());
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Extend Pro (+30d) for All Shops',
      message:
          'Approve and activate Pro (+30d until $formatted) for all ${group.shops.length} shop(s) owned by ${group.displayName}?',
      confirmLabel: 'Activate All (${group.shops.length})',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyAction = true);
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await SupabaseService.instance.adminClient
          .from('shops')
          .update({
            'approval_status': 'approved',
            'approved_at': nowIso,
            'plan': 'pro',
            'subscription_expires_at': nextExpiry.toIso8601String(),
            'is_suspended': false,
          })
          .inFilter('id', group.shops.map((s) => s.id).toList());
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        'Pro (+30d) activated for all ${group.shops.length} shop(s).',
      );
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      PosFeedback.showError(context, SupabaseService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Widget _buildFilterChip(String label, _ShopFilter value) {
    final selected = _filter == value;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.onPrimary : colors.onSurfaceVariant,
          ),
        ),
        selected: selected,
        showCheckmark: false,
        selectedColor: colors.primary,
        backgroundColor: colors.surface,
        side: BorderSide(
          color: selected ? colors.primary : colors.outlineVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  Widget _buildAdminAuthView(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final user = SupabaseService.instance.isReady
        ? SupabaseService.instance.currentAdminUser
        : null;

    if (!SupabaseService.instance.isReady) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off_rounded, size: 56, color: posColors.danger),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Supabase Not Configured',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error ?? 'Configure SUPABASE_URL and SUPABASE_ANON_KEY first.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: user == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                              child: Icon(
                                Icons.admin_panel_settings_outlined,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                _isRegisterMode
                                    ? 'Register Platform Admin'
                                    : 'Platform Admin Sign In',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Separate login for Codegraspers Technologies to approve shops, manage Pro subscriptions, and waive fees.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(
                              value: false,
                              icon: Icon(Icons.login_rounded),
                              label: Text('Admin Sign In'),
                            ),
                            ButtonSegment<bool>(
                              value: true,
                              icon: Icon(Icons.person_add_alt_1_rounded),
                              label: Text('Register Admin'),
                            ),
                          ],
                          selected: {_isRegisterMode},
                          onSelectionChanged: _authBusy
                              ? null
                              : (s) => setState(() {
                                    _isRegisterMode = s.first;
                                    _error = null;
                                  }),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          PosErrorBanner(message: _error!),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Admin Email',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _passwordCtrl,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                        ),
                        if (!_isRegisterMode)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed:
                                  _authBusy ? null : _adminResetPassword,
                              child: const Text('Forgot Password?'),
                            ),
                          ),
                        if (_isRegisterMode) ...[
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: _confirmPasswordCtrl,
                            obscureText: _obscurePassword,
                            decoration: const InputDecoration(
                              labelText: 'Confirm Password',
                              prefixIcon: Icon(Icons.lock_reset_outlined),
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        FilledButton.icon(
                          onPressed: _authBusy
                              ? null
                              : (_isRegisterMode
                                  ? _adminRegister
                                  : _adminSignIn),
                          icon: Icon(
                            _isRegisterMode
                                ? Icons.how_to_reg_rounded
                                : Icons.login_rounded,
                          ),
                          label: Text(
                            _authBusy
                                ? 'Please wait...'
                                : (_isRegisterMode
                                    ? 'Create Admin Account'
                                    : 'Sign In to Admin Portal'),
                          ),
                        ),
                      ],
                    )
                  : _buildPendingAdminApprovalCard(context, user.id, user.email),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPendingAdminApprovalCard(
    BuildContext context,
    String userId,
    String? email,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final safeEmail = (email ?? 'admin@example.com').replaceAll("'", "''");
    final sql =
        "INSERT INTO public.platform_admins (user_id, email)\n"
        "VALUES ('$userId', '$safeEmail')\n"
        "ON CONFLICT (user_id) DO NOTHING;";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          Icons.admin_panel_settings_outlined,
          size: 48,
          color: posColors.warning,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Admin Approval Needed in Supabase',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Signed in as ${email ?? userId}, which is not yet in public.platform_admins.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: SelectableText(
            sql,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            FilledButton.tonalIcon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: sql));
                if (!context.mounted) return;
                PosFeedback.showSuccess(
                  context,
                  'SQL copied! Paste & run it in Supabase SQL Editor.',
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy SQL'),
            ),
            FilledButton.icon(
              onPressed: _loading ? null : _loadPortal,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Check Admin Access'),
            ),
            OutlinedButton.icon(
              style: AppTheme.cancelButtonStyle(context),
              onPressed: _authBusy ? null : _adminSignOut,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign Out'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.bgColor,
    this.borderColor,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color bgColor;
  final Color? borderColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : (borderColor ?? Colors.transparent),
                width: selected ? 1.75 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        style:
                            Theme.of(context).textTheme.titleLarge?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShopAdminCard extends StatelessWidget {
  const _ShopAdminCard({
    required this.shop,
    required this.busy,
    required this.onApproveFree,
    required this.onApprovePro,
    required this.onReject,
    required this.onActivatePro,
    required this.onCustomTrial,
    required this.onWaive,
    required this.onSetFree,
    required this.onToggleSuspend,
  });

  final CloudShopRecord shop;
  final bool busy;
  final VoidCallback onApproveFree;
  final VoidCallback onApprovePro;
  final VoidCallback onReject;
  final VoidCallback onActivatePro;
  final VoidCallback onCustomTrial;
  final VoidCallback onWaive;
  final VoidCallback onSetFree;
  final VoidCallback onToggleSuspend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    final Color badgeColor;
    final Color badgeBg;
    if (shop.isSuspended || shop.isRejected) {
      badgeColor = posColors.danger;
      badgeBg = posColors.dangerContainer;
    } else if (shop.isPendingApproval) {
      badgeColor = posColors.warning;
      badgeBg = posColors.warningContainer;
    } else if (shop.hasProAccess) {
      badgeColor = posColors.success;
      badgeBg = posColors.successContainer;
    } else {
      badgeColor = posColors.info;
      badgeBg = posColors.infoContainer;
    }

    final dateFmt = DateFormat('MMM d, y HH:mm');
    final shortId = shop.id.length >= 8 ? shop.id.substring(0, 8) : shop.id;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Icon(
                    Icons.storefront_rounded,
                    color: badgeColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop.businessName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'ID #$shortId',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    shop.entitlementLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: badgeColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (shop.ownerName != null && shop.ownerName!.isNotEmpty)
                    _InfoLine(
                      icon: Icons.person_outline_rounded,
                      text: '${shop.ownerName}'
                          '${shop.ownerPhone != null && shop.ownerPhone!.isNotEmpty ? ' • ${shop.ownerPhone}' : ''}',
                    ),
                  if (shop.ownerEmail != null && shop.ownerEmail!.isNotEmpty)
                    _InfoLine(
                      icon: Icons.email_outlined,
                      text: shop.ownerEmail!,
                    ),
                  if (shop.registrationNotes != null &&
                      shop.registrationNotes!.isNotEmpty)
                    _InfoLine(
                      icon: Icons.notes_rounded,
                      text: shop.registrationNotes!,
                    ),
                  if (shop.subscriptionExpiresAt != null)
                    _InfoLine(
                      icon: Icons.event_available_outlined,
                      text:
                          'Pro until ${dateFmt.format(shop.subscriptionExpiresAt!.toLocal())}',
                    ),
                  if (shop.isWaived &&
                      shop.waiverReason != null &&
                      shop.waiverReason!.isNotEmpty)
                    _InfoLine(
                      icon: Icons.verified_user_outlined,
                      text: 'Waiver: ${shop.waiverReason}',
                      color: posColors.success,
                    ),
                  _InfoLine(
                    icon: Icons.sync_rounded,
                    text: shop.lastSyncedAt != null
                        ? 'Last synced ${dateFmt.format(shop.lastSyncedAt!.toLocal())}'
                        : 'Not synced yet',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                if (shop.isPendingApproval || shop.isRejected) ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      onPressed: busy ? null : onApprovePro,
                      icon: const Icon(Icons.verified_rounded, size: 16),
                      label: const Text(
                        'Approve Pro',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      onPressed: busy ? null : onApproveFree,
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text(
                        'Approve Free',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ] else if (shop.isSuspended) ...[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy ? null : onToggleSuspend,
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Unsuspend',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      onPressed: busy ? null : onActivatePro,
                      icon: const Icon(
                        Icons.workspace_premium_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Pro (+30d)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      onPressed: busy ? null : onWaive,
                      icon: const Icon(Icons.verified_user_outlined, size: 16),
                      label: const Text(
                        'Waive Fee',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: AppSpacing.xs),
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  enabled: !busy,
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (action) async {
                    switch (action) {
                      case 'pro':
                        onActivatePro();
                        break;
                      case 'trial':
                        onCustomTrial();
                        break;
                      case 'waive':
                        onWaive();
                        break;
                      case 'free':
                        onSetFree();
                        break;
                      case 'reject':
                        onReject();
                        break;
                      case 'suspend':
                        onToggleSuspend();
                        break;
                      case 'copy_id':
                        await Clipboard.setData(ClipboardData(text: shop.id));
                        if (!context.mounted) return;
                        PosFeedback.showSuccess(
                          context,
                          'Shop ID copied to clipboard.',
                        );
                        break;
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'trial',
                      child: Text('Custom Trial / Days'),
                    ),
                    if (shop.isPendingApproval)
                      PopupMenuItem(
                        value: 'reject',
                        child: Text(
                          'Reject Registration',
                          style: TextStyle(color: posColors.danger),
                        ),
                      ),
                    if (!shop.isPendingApproval && !shop.isRejected)
                      const PopupMenuItem(
                        value: 'free',
                        child: Text('Set Free Plan'),
                      ),
                    if (shop.isSuspended) ...[
                      const PopupMenuItem(
                        value: 'pro',
                        child: Text('Extend Pro (+30d)'),
                      ),
                      const PopupMenuItem(
                        value: 'waive',
                        child: Text('Waive Fee'),
                      ),
                    ] else
                      PopupMenuItem(
                        value: 'suspend',
                        child: Text(
                          'Suspend Shop',
                          style: TextStyle(color: posColors.danger),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'copy_id',
                      child: Text('Copy Full Shop ID'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerGroup {
  const _OwnerGroup({
    required this.ownerUserId,
    required this.ownerName,
    required this.ownerPhone,
    required this.ownerEmail,
    required this.shops,
  });

  final String ownerUserId;
  final String? ownerName;
  final String? ownerPhone;
  final String? ownerEmail;
  final List<CloudShopRecord> shops;

  String get displayName {
    if (ownerName != null && ownerName!.trim().isNotEmpty) return ownerName!;
    if (ownerEmail != null && ownerEmail!.trim().isNotEmpty) return ownerEmail!;
    return 'Owner #${ownerUserId.substring(0, 8)}';
  }
}

class _OwnerAdminCard extends StatelessWidget {
  const _OwnerAdminCard({
    required this.group,
    required this.busy,
    required this.onApproveAllPending,
    required this.onExtendAllPro,
    required this.onCustomTrialAll,
    required this.buildShopCard,
  });

  final _OwnerGroup group;
  final bool busy;
  final VoidCallback onApproveAllPending;
  final VoidCallback onExtendAllPro;
  final VoidCallback onCustomTrialAll;
  final Widget Function(CloudShopRecord shop) buildShopCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    final pendingCount = group.shops.where((s) => s.isPendingApproval).length;
    final proCount =
        group.shops.where((s) => !s.isSuspended && s.hasProAccess).length;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.primary,
                  child: const Icon(Icons.person_outline_rounded),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${group.shops.length} shop(s) • $proCount Pro/Waived'
                        '${pendingCount > 0 ? ' • $pendingCount Pending' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (group.ownerPhone != null && group.ownerPhone!.isNotEmpty)
                  IconButton(
                    tooltip: 'Copy Phone',
                    icon: const Icon(Icons.phone_outlined, size: 20),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: group.ownerPhone!),
                      );
                      if (!context.mounted) return;
                      PosFeedback.showSuccess(
                        context,
                        'Copied ${group.ownerPhone}',
                      );
                    },
                  ),
                if (group.ownerEmail != null && group.ownerEmail!.isNotEmpty)
                  IconButton(
                    tooltip: 'Copy Email',
                    icon: const Icon(Icons.email_outlined, size: 20),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: group.ownerEmail!),
                      );
                      if (!context.mounted) return;
                      PosFeedback.showSuccess(
                        context,
                        'Copied ${group.ownerEmail}',
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                if (pendingCount > 0)
                  FilledButton.icon(
                    onPressed: busy ? null : onApproveAllPending,
                    icon: const Icon(Icons.done_all_rounded, size: 16),
                    label: Text('Approve Pending ($pendingCount)'),
                  ),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : onExtendAllPro,
                  icon: Icon(
                    Icons.workspace_premium_rounded,
                    size: 16,
                    color: posColors.success,
                  ),
                  label: Text('All Pro +30d (${group.shops.length})'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : onCustomTrialAll,
                  icon: const Icon(Icons.timer_outlined, size: 16),
                  label: const Text('Custom Trial'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: AppSpacing.xs),
              title: Text(
                'Manage ${group.shops.length} shop(s)',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              children: group.shops
                  .map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: buildShopCard(s),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    this.color,
  });

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: effectiveColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: effectiveColor,
                    fontWeight: color != null ? FontWeight.w600 : null,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
