import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/database/database_backup_service.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/admin/presentation/screens/admin_portal_page.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/cubit/audit_trail_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Standalone page for saving and restoring local SQLite backups (`.db`).
class BackupRestorePage extends StatefulWidget {
  const BackupRestorePage({
    super.key,
    this.initialTabIndex = 0,
  });

  final int initialTabIndex;

  static Future<void> show(
    BuildContext context, {
    int initialTabIndex = 0,
  }) {
    final businessCubit = context.read<BusinessSetupCubit>();
    final groceriesCubit = context.read<GroceriesCubit>();
    final salesHistoryCubit = context.read<SalesHistoryCubit>();
    final expensesCubit = context.read<ExpensesCubit>();
    final auditTrailCubit = context.read<AuditTrailCubit>();

    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: businessCubit),
            BlocProvider.value(value: groceriesCubit),
            BlocProvider.value(value: salesHistoryCubit),
            BlocProvider.value(value: expensesCubit),
            BlocProvider.value(value: auditTrailCubit),
          ],
          child: BackupRestorePage(initialTabIndex: initialTabIndex),
        ),
      ),
    );
  }

  @override
  State<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends State<BackupRestorePage> {
  bool _isBusy = false;
  String? _error;

  bool _cloudLoading = false;
  bool _cloudBusy = false;
  String? _cloudStatusMessage;
  CloudShopRecord? _shopRecord;
  List<CloudShopRecord> _ownedShops = const [];
  int _pendingSyncCount = 0;
  CloudSyncSummary _syncSummary = const CloudSyncSummary();
  bool _autoSyncEnabled = true;
  bool _isOnline = true;
  StreamSubscription<bool>? _connectivitySub;
  List<FileObject> _cloudBackups = const [];
  bool _isPlatformAdmin = false;
  bool _obscurePassword = true;
  bool _isRegisterMode = false;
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
    _refreshCloudState();
  }

  Future<void> _initConnectivity() async {
    final online = await CloudSyncService.instance.isOnline();
    if (mounted) setState(() => _isOnline = online);
    _connectivitySub =
        CloudSyncService.instance.onConnectivityChanged.listen((online) {
      if (!mounted) return;
      setState(() => _isOnline = online);
      if (online && _autoSyncEnabled) {
        _refreshCloudState();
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

  Future<void> _reloadAllCubits() async {
    await Future.wait([
      context.read<BusinessSetupCubit>().load(),
      context.read<GroceriesCubit>().load(),
      context.read<SalesHistoryCubit>().load(),
      context.read<ExpensesCubit>().load(),
      context.read<AuditTrailCubit>().load(),
    ]);
  }

  Future<void> _refreshCloudState() async {
    if (!SupabaseService.instance.isReady ||
        SupabaseService.instance.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _cloudLoading = false;
        _shopRecord = null;
        _ownedShops = const [];
        _cloudBackups = const [];
        _isPlatformAdmin = false;
      });
      return;
    }

    setState(() => _cloudLoading = true);
    try {
      final rawProfile = context.read<BusinessSetupCubit>().state.profile;
      final profile = rawProfile.businessName.trim().isEmpty
          ? rawProfile.copyWith(businessName: 'HustlePOS Shop')
          : rawProfile;
      final shop = await CloudSyncService.instance.ensureShopLinked(profile);
      final ownedShops = await CloudSyncService.instance.listOwnedShops();
      final summary = await CloudSyncService.instance.getSyncSummary();
      final pending = await CloudSyncService.instance.pendingSyncCount();
      final autoSync = await CloudSyncService.instance.isAutoSyncEnabled();
      final online = await CloudSyncService.instance.isOnline();
      final backups = (shop == null || !online)
          ? const <FileObject>[]
          : await CloudSyncService.instance.listCloudBackups(shop.id);
      final isAdmin =
          online ? await SupabaseService.instance.isPlatformAdmin() : false;

      if (!mounted) return;
      setState(() {
        _shopRecord = shop;
        _ownedShops = ownedShops;
        _syncSummary = summary;
        _pendingSyncCount = pending;
        _autoSyncEnabled = autoSync;
        _isOnline = online;
        _cloudBackups = backups;
        _isPlatformAdmin = isAdmin;
        _cloudLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cloudLoading = false;
        _error = 'Cloud status error: $e';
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
      _cloudBusy = true;
      _error = null;
    });
    try {
      await SupabaseService.instance.signIn(email: email, password: password);
      if (!mounted) return;
      PosFeedback.showSuccess(context, 'Signed in to HustlePOS Cloud.');
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Sign in failed: $e');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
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
      setState(() {
        _error = 'Password must be at least 6 characters.';
      });
      return;
    }
    if (password != confirm) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _cloudBusy = true;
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
          'Account created! Verify your email, then sign in to complete registration.',
        );
      }
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Registration failed: $e');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _cloudBusy = true);
    try {
      await CloudSyncService.instance.setSelectedShopId(null);
      await SupabaseService.instance.signOut();
      await _refreshCloudState();
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _switchCloudShop(String shopId) async {
    await CloudSyncService.instance.setSelectedShopId(shopId);
    await _refreshCloudState();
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
                    hintText: 'e.g. Second Branch / Hardware Shop',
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
        _cloudBusy = true;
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
        await _refreshCloudState();
      } catch (e) {
        if (!mounted) return;
        setState(() => _error = 'Failed to register shop: $e');
      } finally {
        if (mounted) setState(() => _cloudBusy = false);
      }
    }

    nameCtrl.dispose();
    ownerCtrl.dispose();
    phoneCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _syncNow() async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;
    setState(() {
      _cloudBusy = true;
      _cloudStatusMessage = 'Syncing pending changes to cloud...';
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
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Sync failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cloudBusy = false;
          _cloudStatusMessage = null;
        });
      }
    }
  }

  Future<void> _syncAllLocalData() async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;
    setState(() {
      _cloudBusy = true;
      _cloudStatusMessage =
          'Uploading all local records (products, sales, stock, expenses)...';
      _error = null;
    });
    try {
      final total = await CloudSyncService.instance.syncAllLocalData(shop);
      if (!mounted) return;
      PosFeedback.showSuccess(
        context,
        'Synced $total local record(s) (products, sales, stock, expenses) to cloud.',
      );
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Full sync failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cloudBusy = false;
          _cloudStatusMessage = null;
        });
      }
    }
  }

  Future<void> _uploadCloudBackup() async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;
    setState(() {
      _cloudBusy = true;
      _cloudStatusMessage = 'Uploading database backup (.db) to cloud...';
      _error = null;
    });
    try {
      final fileName =
          await CloudSyncService.instance.uploadCloudBackup(shop);
      if (!mounted) return;
      PosFeedback.showSuccess(context, 'Uploaded cloud backup: $fileName');
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Cloud backup failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cloudBusy = false;
          _cloudStatusMessage = null;
        });
      }
    }
  }

  Future<void> _restoreCloudBackup(String fileName) async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;

    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Restore Cloud Backup',
      message:
          'Replace your local shop database with "$fileName" from the cloud? Current unsaved local changes will be overwritten.',
      confirmLabel: 'Restore',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _cloudBusy = true;
      _cloudStatusMessage = 'Downloading and restoring "$fileName"...';
      _error = null;
    });
    try {
      await CloudSyncService.instance.restoreCloudBackup(shop.id, fileName);
      if (!mounted) return;
      await _reloadAllCubits();
      if (!mounted) return;
      PosFeedback.showSuccess(context, 'Cloud backup "$fileName" restored.');
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Cloud restore failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cloudBusy = false;
          _cloudStatusMessage = null;
        });
      }
    }
  }

  Future<void> _exportBackup() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final saved = await DatabaseBackupService.exportBackup();
      if (!mounted) return;
      setState(() => _isBusy = false);
      if (saved) {
        PosFeedback.showSuccess(context, 'Backup saved successfully.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _error = 'Backup failed: $e';
        });
      }
    }
  }

  Future<void> _restoreBackup() async {
    if (_isBusy) return;
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Restore Backup',
      message:
          'This will replace your current shop data with the selected backup file. Continue?',
      confirmLabel: 'Restore',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final restored = await DatabaseBackupService.restoreBackup();
      if (!mounted) return;
      if (restored) {
        await _reloadAllCubits();
        if (!mounted) return;
        setState(() => _isBusy = false);
        PosFeedback.showSuccess(context, 'Backup restored successfully.');
      } else {
        setState(() => _isBusy = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _error = 'Restore failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Backup & ',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                TextSpan(
                  text: 'Restore',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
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
                icon: Icon(Icons.smartphone_rounded),
                text: 'Phone Backup',
              ),
              Tab(
                icon: Icon(Icons.cloud_done_outlined),
                text: 'Cloud Backup',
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
                  _buildPhoneBackupTab(context),
                  _buildCloudBackupTab(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneBackupTab(BuildContext context) {
    final posColors = context.posColors;
    return SingleChildScrollView(
      padding: context.responsivePagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            PosErrorBanner(message: _error!),
            const SizedBox(height: AppSpacing.md),
          ],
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
                          color: posColors.successContainer,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusSm,
                          ),
                        ),
                        child: Icon(
                          Icons.save_alt,
                          color: posColors.success,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Save a Copy to Phone',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Save all your products, sales, and records to your phone, SD card, or Google Drive.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: _isBusy ? null : _exportBackup,
                    icon: const Icon(Icons.save_alt),
                    label: Text(_isBusy ? 'Saving...' : 'Save Backup'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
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
                          color: posColors.warningContainer,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusSm,
                          ),
                        ),
                        child: Icon(
                          Icons.restore,
                          color: posColors.warning,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Restore from Phone',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Recover your shop data from a backup file saved on your phone.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _restoreBackup,
                    icon: const Icon(Icons.restore),
                    label: const Text('Choose Backup File'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCloudBackupTab(BuildContext context) {
    return SingleChildScrollView(
      padding: context.responsivePagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            PosErrorBanner(message: _error!),
            const SizedBox(height: AppSpacing.md),
          ],
          _buildCloudBackupCard(context),
        ],
      ),
    );
  }

  Widget _buildCloudBackupCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;
    final user = SupabaseService.instance.isReady
        ? SupabaseService.instance.currentUser
        : null;

    return Card(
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
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Icon(
                    Icons.cloud_sync_rounded,
                    color: posColors.info,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Cloud Backup & Sync',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (_shopRecord != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _shopRecord!.hasProAccess
                          ? posColors.successContainer
                          : posColors.infoContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      _shopRecord!.entitlementLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _shopRecord!.hasProAccess
                            ? posColors.success
                            : posColors.info,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (!SupabaseConfig.isConfigured || !SupabaseService.instance.isReady)
              Text(
                'Offline mode active. To enable cloud backups & online sync, build with --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=....',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else if (user == null) ...[
              Text(
                'Register your shop or sign in to back up online and sync across devices. Your offline POS continues working without an account.',
                style: theme.textTheme.bodyMedium?.copyWith(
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
                onSelectionChanged: _cloudBusy
                    ? null
                    : (selection) => setState(() {
                          _isRegisterMode = selection.first;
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
                onPressed: _cloudBusy
                    ? null
                    : (_isRegisterMode ? _registerShop : _signIn),
                icon: Icon(
                  _isRegisterMode
                      ? Icons.how_to_reg_rounded
                      : Icons.login_rounded,
                ),
                label: Text(
                  _cloudBusy
                      ? 'Please wait...'
                      : (_isRegisterMode ? 'Submit Registration' : 'Sign In'),
                ),
              ),
            ] else if (_cloudLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Signed in as ${user.email ?? user.id}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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
                          color: _isOnline
                              ? posColors.success
                              : posColors.danger,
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
              if (!_isOnline) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: posColors.warningContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    'Device is offline. Your sales and stock changes are saved locally and will sync when internet is restored.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: posColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (_ownedShops.length > 1 && _shopRecord != null) ...[
                const SizedBox(height: AppSpacing.sm),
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
                  onChanged: _cloudBusy
                      ? null
                      : (id) {
                          if (id != null && id != _shopRecord!.id) {
                            _switchCloudShop(id);
                          }
                        },
                ),
              ] else if (_shopRecord != null) ...[
                const SizedBox(height: 2),
                Text(
                  'Shop: ${_shopRecord!.businessName}'
                  '${_shopRecord!.ownerName != null ? ' • ${_shopRecord!.ownerName}' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed:
                      _cloudBusy ? null : _showRegisterAnotherShopDialog,
                  icon: const Icon(Icons.add_business_outlined, size: 18),
                  label: const Text('Register Another Shop'),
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
                onChanged: _cloudBusy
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
                        if (enabled) {
                          await _refreshCloudState();
                        }
                      },
              ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                        _SyncStatChip(
                          label:
                              'Sales: ${_syncSummary.syncedSales} synced / ${_syncSummary.unsyncedSales} pending',
                        ),
                        _SyncStatChip(
                          label:
                              'Expenses: ${_syncSummary.syncedExpenses} synced / ${_syncSummary.unsyncedExpenses} pending',
                        ),
                        _SyncStatChip(
                          label:
                              'Stock: ${_syncSummary.syncedMovements} synced / ${_syncSummary.unsyncedMovements} pending',
                        ),
                        _SyncStatChip(
                          label: 'Products: ${_syncSummary.totalProducts}',
                        ),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.summary,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (item.lastError != null)
                                        Text(
                                          'Error (attempt ${item.attempts}): ${item.lastError}',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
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
                  ],
                ),
              ),
              if (_shopRecord != null && _shopRecord!.isPendingApproval) ...[
                const SizedBox(height: AppSpacing.sm),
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
                        'Your shop registration has been submitted. Once approved in the Admin Portal, Cloud Backup & Sync will unlock here.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: posColors.warning,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextButton.icon(
                        onPressed: _cloudBusy ? null : _refreshCloudState,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Check Approval Status'),
                      ),
                    ],
                  ),
                ),
              ] else if (_shopRecord != null && _shopRecord!.isRejected) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: posColors.dangerContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    'This shop registration was not approved. Please contact Codegraspers Technologies.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: posColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else if (_shopRecord != null && !_shopRecord!.hasProAccess) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: posColors.warningContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    _shopRecord!.isSuspended
                        ? 'Cloud access is suspended for this shop.'
                        : 'Cloud Sync & Cloud Backups require an active Pro or Waived plan. Contact Codegraspers Technologies to activate.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: posColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (_cloudBusy) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: posColors.infoContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: posColors.info,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _cloudStatusMessage ?? 'Syncing with cloud...',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: posColors.info,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      LinearProgressIndicator(
                        color: posColors.info,
                        backgroundColor: colors.surface,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed: (_cloudBusy ||
                            !_isOnline ||
                            _shopRecord == null ||
                            !_shopRecord!.hasProAccess)
                        ? null
                        : _syncNow,
                    icon: const Icon(Icons.sync_rounded),
                    label: Text(_cloudBusy ? 'Working...' : 'Sync Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_cloudBusy ||
                            !_isOnline ||
                            _shopRecord == null ||
                            !_shopRecord!.hasProAccess)
                        ? null
                        : _syncAllLocalData,
                    icon: const Icon(Icons.cloud_done_outlined),
                    label: const Text('Sync All Local Data'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_cloudBusy ||
                            !_isOnline ||
                            _shopRecord == null ||
                            !_shopRecord!.hasProAccess)
                        ? null
                        : _uploadCloudBackup,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Upload Cloud Backup (.db)'),
                  ),
                  if (_isPlatformAdmin)
                    FilledButton.tonalIcon(
                      onPressed: _cloudBusy
                          ? null
                          : () => AdminPortalPage.show(context),
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      label: const Text('Admin Portal'),
                    ),
                  OutlinedButton.icon(
                    style: AppTheme.cancelButtonStyle(context),
                    onPressed: _cloudBusy ? null : _signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sign Out'),
                  ),
                ],
              ),
              if (_cloudBackups.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Recent Cloud Backups',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                ..._cloudBackups.map(
                  (file) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.storage_rounded),
                    title: Text(file.name),
                    trailing: TextButton(
                      onPressed: _cloudBusy
                          ? null
                          : () => _restoreCloudBackup(file.name),
                      child: const Text('Restore'),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SyncStatChip extends StatelessWidget {
  const _SyncStatChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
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
