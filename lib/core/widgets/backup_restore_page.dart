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
  const BackupRestorePage({super.key});

  static Future<void> show(BuildContext context) {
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
          child: const BackupRestorePage(),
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
  CloudShopRecord? _shopRecord;
  int _pendingSyncCount = 0;
  List<FileObject> _cloudBackups = const [];
  bool _isPlatformAdmin = false;
  bool _obscurePassword = true;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refreshCloudState();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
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
      final pending = await CloudSyncService.instance.pendingSyncCount();
      final backups = shop == null
          ? const <FileObject>[]
          : await CloudSyncService.instance.listCloudBackups(shop.id);
      final isAdmin = await SupabaseService.instance.isPlatformAdmin();

      if (!mounted) return;
      setState(() {
        _shopRecord = shop;
        _pendingSyncCount = pending;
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

  Future<void> _signIn({required bool isSignUp}) async {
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
      if (isSignUp) {
        await SupabaseService.instance.signUp(email: email, password: password);
        if (!mounted) return;
        PosFeedback.showSuccess(
          context,
          'Account created. If email confirmation is enabled, verify your email then sign in.',
        );
      } else {
        await SupabaseService.instance.signIn(email: email, password: password);
        if (!mounted) return;
        PosFeedback.showSuccess(context, 'Signed in to HustlePOS Cloud.');
      }
      await _refreshCloudState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Authentication failed: $e');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _cloudBusy = true);
    try {
      await SupabaseService.instance.signOut();
      await _refreshCloudState();
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _syncNow() async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;
    setState(() {
      _cloudBusy = true;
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
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _uploadCloudBackup() async {
    final shop = _shopRecord;
    if (shop == null || _cloudBusy) return;
    setState(() {
      _cloudBusy = true;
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
      if (mounted) setState(() => _cloudBusy = false);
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
      if (mounted) setState(() => _cloudBusy = false);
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
                'Sign in only when you want to back up your shop to the cloud or sync across devices. Your offline POS continues working without an account.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed:
                        _cloudBusy ? null : () => _signIn(isSignUp: false),
                    icon: const Icon(Icons.login_rounded),
                    label: Text(_cloudBusy ? 'Signing in...' : 'Sign In'),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        _cloudBusy ? null : () => _signIn(isSignUp: true),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Create Account'),
                  ),
                ],
              ),
            ] else if (_cloudLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Text(
                'Signed in as ${user.email ?? user.id}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '$_pendingSyncCount pending change(s) in local sync queue',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (_shopRecord != null && !_shopRecord!.hasProAccess) ...[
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
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed: (_cloudBusy ||
                            _shopRecord == null ||
                            !_shopRecord!.hasProAccess)
                        ? null
                        : _syncNow,
                    icon: const Icon(Icons.sync_rounded),
                    label: Text(_cloudBusy ? 'Working...' : 'Sync Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: (_cloudBusy ||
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
