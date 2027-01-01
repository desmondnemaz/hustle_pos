import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/password_reset_dialog.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/admin/presentation/screens/admin_portal_page.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';

/// Dedicated Account & Profile page for Shop Owner sign-in, shop registration,
/// multi-shop switching, plan/approval status, and Automatic/Manual sync mode.
class CloudAccountPage extends StatefulWidget {
  const CloudAccountPage({super.key});

  static Future<void> show(BuildContext context) {
    final businessCubit = context.read<BusinessSetupCubit>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: businessCubit,
          child: const CloudAccountPage(),
        ),
      ),
    );
  }

  @override
  State<CloudAccountPage> createState() => _CloudAccountPageState();
}

class _CloudAccountPageState extends State<CloudAccountPage> {
  bool _loading = false;
  bool _busy = false;
  String? _statusMessage;
  String? _error;

  CloudShopRecord? _shopRecord;
  List<CloudShopRecord> _ownedShops = const [];
  CloudSyncSummary _syncSummary = const CloudSyncSummary();
  int _pendingSyncCount = 0;
  bool _autoSyncEnabled = true;
  bool _isOnline = true;
  bool _isPlatformAdmin = false;
  StreamSubscription<bool>? _connectivitySub;

  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _ownerPhoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final existingName =
        context.read<BusinessSetupCubit>().state.profile.businessName.trim();
    if (existingName.isNotEmpty) {
      _shopNameCtrl.text = existingName;
    }
    _initConnectivity();
    _refreshState();
  }

  Future<void> _initConnectivity() async {
    final online = await CloudSyncService.instance.isOnline();
    if (mounted) setState(() => _isOnline = online);
    _connectivitySub =
        CloudSyncService.instance.onConnectivityChanged.listen((online) {
      if (!mounted) return;
      setState(() => _isOnline = online);
      if (online && _autoSyncEnabled) {
        _refreshState();
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _shopNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _ownerPhoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshState() async {
    if (!SupabaseService.instance.isReady ||
        SupabaseService.instance.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _shopRecord = null;
        _ownedShops = const [];
        _isPlatformAdmin = false;
      });
      return;
    }

    setState(() => _loading = true);
    try {
      final rawProfile = context.read<BusinessSetupCubit>().state.profile;
      final profile = rawProfile.businessName.trim().isEmpty
          ? rawProfile.copyWith(businessName: 'HustlePOS Shop')
          : rawProfile;
      final online = await CloudSyncService.instance.isOnline();
      final shop = await CloudSyncService.instance.ensureShopLinked(profile);
      final ownedShops = await CloudSyncService.instance.listOwnedShops();
      final summary = await CloudSyncService.instance.getSyncSummary();
      final pending = await CloudSyncService.instance.pendingSyncCount();
      final autoSync = await CloudSyncService.instance.isAutoSyncEnabled();
    final isAdminAuthorized =
        online ? await SupabaseService.instance.isAdminSessionAuthorized() : false;

      if (!mounted) return;
      setState(() {
        _isOnline = online;
        _shopRecord = shop;
        _ownedShops = ownedShops;
        _syncSummary = summary;
        _pendingSyncCount = pending;
        _autoSyncEnabled = autoSync;
        _isPlatformAdmin = isAdminAuthorized;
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

  Future<void> _signIn() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.length < 6) {
      setState(() {
        _error = 'Enter a valid email and a password of at least 6 characters.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = 'Signing in...';
      _error = null;
    });
    try {
      await SupabaseService.instance.signIn(email: email, password: password);
      if (!mounted) return;
      PosFeedback.showSuccess(context, 'Signed in to HustlePOS Cloud.');
      await _refreshState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = null;
        });
      }
    }
  }

  Future<void> _registerShop() async {
    final shopName = _shopNameCtrl.text.trim();
    final ownerName = _ownerNameCtrl.text.trim();
    final ownerPhone = _ownerPhoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;

    if (shopName.isEmpty || ownerName.isEmpty || ownerPhone.isEmpty) {
      setState(() {
        _error = 'Enter your Shop Name, Owner Full Name, and Phone Number.';
      });
      return;
    }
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
      _busy = true;
      _statusMessage = 'Submitting shop registration...';
      _error = null;
    });
    try {
      await SupabaseService.instance.signUp(email: email, password: password);
      if (!mounted) return;

      final profile = context.read<BusinessSetupCubit>().state.profile;
      if (SupabaseService.instance.currentUser != null) {
        await CloudSyncService.instance.registerShop(
          profile: profile,
          shopName: shopName,
          ownerName: ownerName,
          ownerPhone: ownerPhone,
          notes: _notesCtrl.text,
        );
        if (!mounted) return;
        PosFeedback.showSuccess(
          context,
          'Registration submitted! Waiting for admin approval.',
        );
      } else {
        PosFeedback.showSuccess(
          context,
          'Account created! Verify your email, then sign in to finish.',
        );
      }
      await _refreshState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = null;
        });
      }
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await CloudSyncService.instance.setSelectedShopId(null);
      await SupabaseService.instance.signOut();
      await _refreshState();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteCloudAccount() async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Delete Cloud Account',
      message:
          'This permanently deletes your HustlePOS cloud account, registered shops, and cloud backups. Your local offline POS data on this device will NOT be deleted. Continue?',
      confirmLabel: 'Delete Account',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Deleting cloud account...';
      _error = null;
    });
    try {
      await CloudSyncService.instance.deleteCloudAccount();
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        'Cloud account deleted. Local offline POS data is untouched.',
      );
      await _refreshState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = null;
        });
      }
    }
  }

  Future<void> _resetPassword() async {
    final reset = await PasswordResetDialog.show(
      context,
      initialEmail: _emailCtrl.text.trim(),
    );
    if (reset && mounted) {
      await _refreshState();
    }
  }

  Future<void> _switchShop(String shopId) async {
    await CloudSyncService.instance.setSelectedShopId(shopId);
    await _refreshState();
  }

  Future<void> _syncNow() async {
    final shop = _shopRecord;
    if (shop == null || _busy) return;
    setState(() {
      _busy = true;
      _statusMessage = 'Syncing pending changes to cloud...';
      _error = null;
    });
    try {
      final synced = await CloudSyncService.instance.syncPendingQueue(shop);
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        synced == 0
            ? 'Everything is already up to date.'
            : 'Synced $synced pending item(s) to cloud.',
      );
      await _refreshState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = SupabaseService.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusMessage = null;
        });
      }
    }
  }

  Future<void> _showRegisterAnotherShopDialog() async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController(
      text: _shopRecord?.ownerName ?? '',
    );
    final phoneCtrl = TextEditingController(
      text: _shopRecord?.ownerPhone ?? '',
    );
    final notesCtrl = TextEditingController();
    String? dialogError;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            'Register Another Shop',
            style: Theme.of(dialogCtx).textTheme.titleLarge,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dialogError != null) ...[
                  PosErrorBanner(message: dialogError!),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Shop / Business Name *',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: ownerCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Owner / Manager Name *',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone / WhatsApp Number *',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                  ),
                  maxLength: 120,
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              style: AppTheme.cancelButtonStyle(dialogCtx),
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty ||
                    ownerCtrl.text.trim().isEmpty ||
                    phoneCtrl.text.trim().isEmpty) {
                  setDialogState(
                    () => dialogError =
                        'Shop name, owner name, and phone are required.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );

    if (submitted == true && mounted) {
      setState(() {
        _busy = true;
        _statusMessage = 'Registering new shop...';
        _error = null;
      });
      try {
        final profile = context.read<BusinessSetupCubit>().state.profile;
        await CloudSyncService.instance.createAdditionalShop(
          profile: profile,
          shopName: nameCtrl.text,
          ownerName: ownerCtrl.text,
          ownerPhone: phoneCtrl.text,
          notes: notesCtrl.text,
        );
        if (!mounted) return;
        PosFeedback.showSuccess(
          context,
          'New shop registered! Waiting for admin approval.',
        );
        await _refreshState();
      } catch (e) {
        if (!mounted) return;
        setState(() => _error = SupabaseService.friendlyError(e));
      } finally {
        if (mounted) {
          setState(() {
            _busy = false;
            _statusMessage = null;
          });
        }
      }
    }

    nameCtrl.dispose();
    ownerCtrl.dispose();
    phoneCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final user = SupabaseService.instance.isReady
        ? SupabaseService.instance.currentUser
        : null;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Account & ',
                  style: theme.textTheme.titleLarge,
                ),
                TextSpan(
                  text: 'Profile',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colors.primary,
                  ),
                ),
              ],
            ),
          ),
          actions: [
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
              Tab(
                icon: Icon(Icons.storefront_outlined),
                text: 'Shop Account',
              ),
              Tab(
                icon: Icon(Icons.admin_panel_settings_outlined),
                text: 'Admin Account',
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: TabBarView(
                children: [
                  _buildShopAccountTab(context, user),
                  _buildAdminAccountTab(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShopAccountTab(BuildContext context, dynamic user) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: context.responsivePagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            PosErrorBanner(message: _error!),
            const SizedBox(height: AppSpacing.md),
          ],
          if (!SupabaseConfig.isConfigured || !SupabaseService.instance.isReady)
            Card(
              child: Padding(
                padding: AppSpacing.cardPadding,
                child: Text(
                  'Cloud features are not configured in this build. Offline POS and Phone Backups work normally.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (user == null)
            _buildAuthCard(context)
          else if (_loading)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            _buildProfileCard(context, user.email ?? user.id),
            const SizedBox(height: AppSpacing.md),
            _buildSyncStatusCard(context),
          ],
        ],
      ),
    );
  }

  Widget _buildAdminAccountTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final adminUser = SupabaseService.instance.isReady
        ? SupabaseService.instance.currentAdminUser
        : null;

    return SingleChildScrollView(
      padding: context.responsivePagePadding,
      child: Card(
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Icon(
                      Icons.admin_panel_settings_outlined,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Platform Admin Account',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (adminUser != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _isPlatformAdmin
                            ? posColors.successContainer
                            : posColors.warningContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusSm,
                        ),
                      ),
                      child: Text(
                        _isPlatformAdmin ? 'ADMIN ACTIVE' : 'PENDING SQL',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _isPlatformAdmin
                              ? posColors.success
                              : posColors.warning,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                adminUser == null
                    ? 'Admin sign-in is completely separate from your Shop Account. Sign in here to approve shops, manage Pro plans, and waive fees without affecting any shop session.'
                    : 'Signed in as ${adminUser.email ?? adminUser.id} (isolated from Shop Account).',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed: !SupabaseService.instance.isReady
                        ? null
                        : () async {
                            await AdminPortalPage.show(context);
                            if (mounted) await _refreshState();
                          },
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: Text(
                      adminUser == null
                          ? 'Admin Sign In / Register'
                          : 'Open Admin Portal',
                    ),
                  ),
                  if (adminUser != null)
                    OutlinedButton.icon(
                      style: AppTheme.cancelButtonStyle(context),
                      onPressed: () async {
                        await SupabaseService.instance.adminSignOut();
                        if (mounted) await _refreshState();
                      },
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Admin Sign Out'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAuthCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: posColors.infoContainer,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Icon(
                        Icons.account_circle_outlined,
                        color: posColors.info,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _isRegisterMode ? 'Register Shop' : 'Shop Owner Sign In',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Sign in or register your shop for Cloud Sync & Pro plans. Offline POS works without an account.',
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
                      label: Text('Sign In'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.storefront_rounded),
                      label: Text('Register Shop'),
                    ),
                  ],
                  selected: {_isRegisterMode},
                  onSelectionChanged: _busy
                      ? null
                      : (s) => setState(() {
                            _isRegisterMode = s.first;
                            _error = null;
                          }),
                ),
                const SizedBox(height: AppSpacing.md),
                if (_isRegisterMode) ...[
                  TextField(
                    controller: _shopNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Shop / Business Name',
                      prefixIcon: Icon(Icons.store_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _ownerNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Owner Full Name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _ownerPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone / WhatsApp Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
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
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                ),
                if (!_isRegisterMode)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _resetPassword,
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
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      hintText: 'e.g. Main branch, requesting Pro',
                      prefixIcon: Icon(Icons.notes_outlined),
                    ),
                    maxLength: 120,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed:
                      _busy ? null : (_isRegisterMode ? _registerShop : _signIn),
                  icon: Icon(
                    _isRegisterMode
                        ? Icons.how_to_reg_rounded
                        : Icons.login_rounded,
                  ),
                  label: Text(
                    _busy
                        ? (_statusMessage ?? 'Please wait...')
                        : (_isRegisterMode ? 'Submit Registration' : 'Sign In'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfileCard(BuildContext context, String identity) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        identity,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_shopRecord?.ownerName != null &&
                          _shopRecord!.ownerName!.isNotEmpty)
                        Text(
                          _shopRecord!.ownerName!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _isOnline
                        ? posColors.successContainer
                        : posColors.dangerContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isOnline
                            ? Icons.wifi_rounded
                            : Icons.wifi_off_rounded,
                        size: 13,
                        color:
                            _isOnline ? posColors.success : posColors.danger,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isOnline ? 'Online' : 'Offline',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _isOnline
                              ? posColors.success
                              : posColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_ownedShops.length > 1 && _shopRecord != null)
              DropdownButtonFormField<String>(
                initialValue: _ownedShops.any((s) => s.id == _shopRecord!.id)
                    ? _shopRecord!.id
                    : _ownedShops.first.id,
                decoration: const InputDecoration(
                  labelText: 'Active Cloud Shop',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                items: _ownedShops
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
                onChanged: _busy
                    ? null
                    : (id) {
                        if (id != null && id != _shopRecord!.id) {
                          _switchShop(id);
                        }
                      },
              )
            else if (_shopRecord != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Shop: ${_shopRecord!.businessName}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _shopRecord!.hasProAccess
                          ? posColors.successContainer
                          : posColors.warningContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      _shopRecord!.entitlementLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _shopRecord!.hasProAccess
                            ? posColors.success
                            : posColors.warning,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : _showRegisterAnotherShopDialog,
                icon: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Register Another Shop'),
              ),
            ),
            if (_shopRecord != null && _shopRecord!.isPendingApproval) ...[
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: posColors.warningContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Waiting for Admin Approval',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: posColors.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Your shop registration is pending approval. Once approved, Cloud Sync & Pro features will unlock.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: posColors.warning,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _refreshState,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Check Approval Status'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  style: AppTheme.cancelButtonStyle(context),
                  onPressed: _busy ? null : _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign Out'),
                ),
                if (!_isPlatformAdmin)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: posColors.danger,
                    ),
                    onPressed: (_busy || !_isOnline)
                        ? null
                        : _deleteCloudAccount,
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('Delete Cloud Account'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncStatusCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sync Settings & Status',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                _autoSyncEnabled
                    ? 'Sync Mode: Automatic'
                    : 'Sync Mode: Manual',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                _autoSyncEnabled
                    ? 'Automatically syncs when internet is connected'
                    : 'Only syncs when you tap "Sync Now" (saves mobile data)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              value: _autoSyncEnabled,
              onChanged: _busy
                  ? null
                  : (enabled) async {
                      setState(() => _autoSyncEnabled = enabled);
                      await CloudSyncService.instance
                          .setAutoSyncEnabled(enabled);
                      if (!mounted) return;
                      PosFeedback.showSuccess(
                        context,
                        enabled
                            ? 'Automatic syncing enabled.'
                            : 'Switched to manual syncing.',
                      );
                      if (enabled) await _refreshState();
                    },
            ),
            const Divider(),
            Row(
              children: [
                Icon(
                  _pendingSyncCount == 0
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_queue_rounded,
                  size: 16,
                  color: _pendingSyncCount == 0
                      ? posColors.success
                      : posColors.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _pendingSyncCount == 0
                        ? 'All queued changes synced'
                        : '$_pendingSyncCount pending change(s) waiting to sync',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _pendingSyncCount == 0
                          ? posColors.success
                          : posColors.warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: 4,
              children: [
                _StatPill(
                  label:
                      'Sales: ${_syncSummary.syncedSales} synced / ${_syncSummary.unsyncedSales} pending',
                ),
                _StatPill(
                  label:
                      'Expenses: ${_syncSummary.syncedExpenses} synced / ${_syncSummary.unsyncedExpenses} pending',
                ),
                _StatPill(
                  label:
                      'Stock: ${_syncSummary.syncedMovements} synced / ${_syncSummary.unsyncedMovements} pending',
                ),
                _StatPill(label: 'Products: ${_syncSummary.totalProducts}'),
              ],
            ),
            if (_syncSummary.pendingItems.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'View Pending Items (${_syncSummary.pendingItems.length})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                children: _syncSummary.pendingItems.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          item.lastError != null
                              ? Icons.error_outline_rounded
                              : Icons.schedule_rounded,
                          size: 15,
                          color: item.lastError != null
                              ? posColors.danger
                              : posColors.warning,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.summary,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (item.lastError != null)
                                Text(
                                  'Error (attempt ${item.attempts}): ${item.lastError}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: posColors.danger,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(
                color: posColors.info,
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: (_busy ||
                      !_isOnline ||
                      _shopRecord == null ||
                      !_shopRecord!.hasProAccess)
                  ? null
                  : _syncNow,
              icon: const Icon(Icons.sync_rounded),
              label: Text(
                _busy ? (_statusMessage ?? 'Syncing...') : 'Sync Now',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
