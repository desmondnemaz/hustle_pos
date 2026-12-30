import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/database/database_backup_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/cubit/audit_trail_cubit.dart';

/// Dialog for saving and restoring local SQLite database backups (`.db`).
class PosBackupDialog extends StatefulWidget {
  const PosBackupDialog({super.key});

  static Future<void> show(BuildContext context) {
    final businessCubit = context.read<BusinessSetupCubit>();
    final groceriesCubit = context.read<GroceriesCubit>();
    final salesHistoryCubit = context.read<SalesHistoryCubit>();
    final expensesCubit = context.read<ExpensesCubit>();
    final auditTrailCubit = context.read<AuditTrailCubit>();

    return showDialog<void>(
      context: context,
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: businessCubit),
          BlocProvider.value(value: groceriesCubit),
          BlocProvider.value(value: salesHistoryCubit),
          BlocProvider.value(value: expensesCubit),
          BlocProvider.value(value: auditTrailCubit),
        ],
        child: const PosBackupDialog(),
      ),
    );
  }

  @override
  State<PosBackupDialog> createState() => _PosBackupDialogState();
}

class _PosBackupDialogState extends State<PosBackupDialog> {
  bool _isBusy = false;
  String? _error;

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
        Navigator.of(context).pop();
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
        await Future.wait([
          context.read<BusinessSetupCubit>().load(),
          context.read<GroceriesCubit>().load(),
          context.read<SalesHistoryCubit>().load(),
          context.read<ExpensesCubit>().load(),
          context.read<AuditTrailCubit>().load(),
        ]);
        if (!mounted) return;
        Navigator.of(context).pop();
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

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.backup_outlined, color: posColors.success),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              'Backup & Restore',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                PosErrorBanner(message: _error!),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                'Save a copy of your shop database (.db) to Downloads, Drive, or USB, or restore from a previous backup.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: _isBusy ? null : _exportBackup,
                icon: const Icon(Icons.save_alt),
                label: Text(_isBusy ? 'Working...' : 'Save Backup (.db)'),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: _isBusy ? null : _restoreBackup,
                icon: const Icon(Icons.restore),
                label: const Text('Restore from Backup'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
