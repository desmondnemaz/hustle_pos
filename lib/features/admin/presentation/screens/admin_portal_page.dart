import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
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
    if (email.isEmpty || !email.contains('@') || password.length < 6) {
      setState(() {
        _error = 'Enter a valid admin email and password (6+ characters).';
      });
      return;
    }
    setState(() {
      _authBusy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.signIn(email: email, password: password);
      if (!mounted) return;
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Admin sign in failed: $e');
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _adminRegister() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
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
      await SupabaseService.instance.signUp(email: email, password: password);
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        SupabaseService.instance.currentUser != null
            ? 'Admin account created. Approve it in Supabase SQL Editor.'
            : 'Account created! Verify your email, then sign in here.',
      );
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Admin registration failed: $e');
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
      await SupabaseService.instance.signOut();
      if (!mounted) return;
      await _loadPortal();
    } finally {
      if (mounted) setState(() => _authBusy = false);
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

      final isAdmin = await SupabaseService.instance.isPlatformAdmin();
      if (!mounted) return;

      if (!isAdmin) {
        setState(() {
          _loading = false;
          _isAdmin = false;
        });
        return;
      }

      final rows = await SupabaseService.instance.client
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
        _error = 'Failed to load shops: $e';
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
      await SupabaseService.instance.client
          .from('shops')
          .update(updates)
          .eq('id', shop.id);
      if (!mounted) return;
      PosFeedback.showSuccess(context, successMessage);
      await _loadPortal();
    } catch (e) {
      if (!mounted) return;
      PosFeedback.showError(context, 'Update failed: $e');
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
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                _SummaryMetricCard(
                                  label: 'Total Shops',
                                  value: '$totalCount',
                                  color: colors.primary,
                                  bgColor: colors.primaryContainer,
                                ),
                                _SummaryMetricCard(
                                  label: 'Pending',
                                  value: '$pendingCount',
                                  color: posColors.warning,
                                  bgColor: posColors.warningContainer,
                                ),
                                _SummaryMetricCard(
                                  label: 'Pro / Waived',
                                  value: '$proOrWaivedCount',
                                  color: posColors.success,
                                  bgColor: posColors.successContainer,
                                ),
                                _SummaryMetricCard(
                                  label: 'Free',
                                  value: '$freeCount',
                                  color: posColors.info,
                                  bgColor: posColors.infoContainer,
                                ),
                                _SummaryMetricCard(
                                  label: 'Suspended',
                                  value: '$suspendedCount',
                                  color: posColors.danger,
                                  bgColor: posColors.dangerContainer,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _searchCtrl,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search_rounded),
                                hintText:
                                    'Search shop, owner name, phone, email, or notes...',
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
                                  _buildFilterChip('Free', _ShopFilter.free),
                                  _buildFilterChip(
                                      'Rejected', _ShopFilter.rejected),
                                  _buildFilterChip(
                                      'Suspended', _ShopFilter.suspended),
                                ],
                              ),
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

  Widget _buildFilterChip(String label, _ShopFilter value) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: FilterChip(
        label: Text(label),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  Widget _buildAdminAuthView(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final user = SupabaseService.instance.isReady
        ? SupabaseService.instance.currentUser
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
    required this.label,
    required this.value,
    required this.color,
    required this.bgColor,
  });

  final String label;
  final String value;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 140),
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
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    shop.businessName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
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
            const SizedBox(height: AppSpacing.xs),
            if (shop.ownerName != null && shop.ownerName!.isNotEmpty)
              Text(
                'Owner: ${shop.ownerName}'
                '${shop.ownerPhone != null && shop.ownerPhone!.isNotEmpty ? ' • ${shop.ownerPhone}' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (shop.ownerEmail != null && shop.ownerEmail!.isNotEmpty)
              Text(
                'Email: ${shop.ownerEmail}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            if (shop.registrationNotes != null &&
                shop.registrationNotes!.isNotEmpty)
              Text(
                'Notes: ${shop.registrationNotes}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            Text(
              'Shop ID: ${shop.id}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (shop.subscriptionExpiresAt != null)
              Text(
                'Pro expires: ${dateFmt.format(shop.subscriptionExpiresAt!.toLocal())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            if (shop.isWaived &&
                shop.waiverReason != null &&
                shop.waiverReason!.isNotEmpty)
              Text(
                'Waiver reason: ${shop.waiverReason}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: posColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (shop.lastSyncedAt != null)
              Text(
                'Last synced: ${dateFmt.format(shop.lastSyncedAt!.toLocal())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            if (shop.isPendingApproval || shop.isRejected) ...[
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  FilledButton.icon(
                    onPressed: busy ? null : onApprovePro,
                    icon: const Icon(Icons.verified_rounded, size: 18),
                    label: const Text('Approve + Pro (+30d)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onApproveFree,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Approve (Free)'),
                  ),
                  if (shop.isPendingApproval)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: posColors.danger,
                        side: BorderSide(color: posColors.danger),
                      ),
                      onPressed: busy ? null : onReject,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Reject'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton.tonalIcon(
                  onPressed: busy ? null : onActivatePro,
                  icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                  label: const Text('Pro (+30d)'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : onWaive,
                  icon: const Icon(Icons.verified_user_outlined, size: 18),
                  label: const Text('Waive Fee'),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : onSetFree,
                  icon: const Icon(Icons.money_off_rounded, size: 18),
                  label: const Text('Set Free'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        shop.isSuspended ? posColors.success : posColors.danger,
                    side: BorderSide(
                      color: shop.isSuspended
                          ? posColors.success
                          : posColors.danger,
                    ),
                  ),
                  onPressed: busy ? null : onToggleSuspend,
                  icon: Icon(
                    shop.isSuspended
                        ? Icons.check_circle_outline_rounded
                        : Icons.block_rounded,
                    size: 18,
                  ),
                  label: Text(shop.isSuspended ? 'Unsuspend' : 'Suspend'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
