import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/staff_branches/domain/branch_and_staff.dart';
import 'package:hustle_pos/features/staff_branches/presentation/cubit/staff_branch_cubit.dart';
import 'package:hustle_pos/features/staff_branches/presentation/cubit/staff_branch_state.dart';

/// Standalone page for managing shop branches, cashiers/staff, and switching
/// the active branch or cashier on this terminal.
class StaffBranchesScreen extends StatelessWidget {
  const StaffBranchesScreen({super.key});

  static Future<void> show(BuildContext context) {
    final cubit = context.read<StaffBranchCubit>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: const StaffBranchesScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Staff & ',
                  style: theme.textTheme.titleLarge,
                ),
                TextSpan(
                  text: 'Branches',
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
                text: 'Branches',
              ),
              Tab(
                icon: Icon(Icons.badge_outlined),
                text: 'Staff & Cashiers',
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: BlocBuilder<StaffBranchCubit, StaffBranchState>(
                builder: (context, state) {
                  if (state.status == StaffBranchStatus.loading &&
                      state.branches.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  return Column(
                    children: [
                      _ActiveTerminalBanner(state: state),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _BranchesTab(state: state),
                            _StaffTab(state: state),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveTerminalBanner extends StatelessWidget {
  const _ActiveTerminalBanner({required this.state});

  final StaffBranchState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final posColors = context.posColors;
    final branchName = state.activeBranch?.name ?? 'Main Branch';
    final staffName = state.activeStaff?.fullName ?? 'Owner';
    final roleLabel = state.activeStaff?.role.label ?? 'Owner';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        0,
      ),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: posColors.successContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.store_rounded, size: 18, color: posColors.success),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Branch: $branchName',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: posColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_rounded, size: 18, color: posColors.success),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Active Cashier: $staffName ($roleLabel)',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: posColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BranchesTab extends StatelessWidget {
  const _BranchesTab({required this.state});

  final StaffBranchState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return ListView(
      padding: context.responsivePagePadding,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => _showBranchForm(context),
            icon: const Icon(Icons.add_business_rounded),
            label: const Text('Add Branch'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (state.branches.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Center(
                child: Text(
                  'No branches yet. Add your first branch above.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          ...state.branches.map((branch) {
            final isSelected = branch.id == state.activeBranchId;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              branch.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (isSelected)
                            _StatusBadge(
                              label: 'ACTIVE',
                              color: posColors.success,
                              bgColor: posColors.successContainer,
                            )
                          else if (!branch.isActive)
                            _StatusBadge(
                              label: 'INACTIVE',
                              color: posColors.danger,
                              bgColor: posColors.dangerContainer,
                            ),
                        ],
                      ),
                      if (branch.location != null &&
                          branch.location!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Location: ${branch.location}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (branch.phone != null && branch.phone!.isNotEmpty)
                        Text(
                          'Phone: ${branch.phone}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (!isSelected && branch.isActive)
                            FilledButton.tonalIcon(
                              onPressed: () async {
                                await context
                                    .read<StaffBranchCubit>()
                                    .setActiveBranch(branch.id);
                                if (!context.mounted) return;
                                PosFeedback.showSuccess(
                                  context,
                                  'Switched active branch to ${branch.name}.',
                                );
                              },
                              icon: const Icon(Icons.check_circle_outline,
                                  size: 18),
                              label: const Text('Use This Branch'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showBranchForm(context, existing: branch),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showBranchForm(
    BuildContext context, {
    Branch? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final locationCtrl = TextEditingController(text: existing?.location ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    var isActive = existing?.isActive ?? true;
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Add Branch' : 'Edit Branch',
            style: Theme.of(dialogCtx).textTheme.titleLarge,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null) ...[
                  PosErrorBanner(message: error!),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Branch Name *',
                    hintText: 'e.g. CBD Branch, Main Shop',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: locationCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Location / Address',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Branch Phone',
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Branch Active'),
                  value: isActive,
                  onChanged: (existing?.isDefault ?? false)
                      ? null
                      : (v) => setDialogState(() => isActive = v),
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
                if (nameCtrl.text.trim().isEmpty) {
                  setDialogState(() => error = 'Branch name is required.');
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && context.mounted) {
      await context.read<StaffBranchCubit>().saveBranch(
            existing: existing,
            name: nameCtrl.text,
            location: locationCtrl.text,
            phone: phoneCtrl.text,
            isActive: isActive,
          );
      if (!context.mounted) return;
      PosFeedback.showSuccess(
        context,
        existing == null ? 'Branch added.' : 'Branch updated.',
      );
    }

    nameCtrl.dispose();
    locationCtrl.dispose();
    phoneCtrl.dispose();
  }
}

class _StaffTab extends StatelessWidget {
  const _StaffTab({required this.state});

  final StaffBranchState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return ListView(
      padding: context.responsivePagePadding,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => _showStaffForm(context),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Add Staff / Cashier'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (state.staff.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Center(
                child: Text(
                  'No staff members yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          ...state.staff.map((member) {
            final isSelected = member.id == state.activeStaffId;
            final branchName = state.branches
                    .where((b) => b.id == member.branchId)
                    .firstOrNull
                    ?.name ??
                'Main Branch';

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              member.fullName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _StatusBadge(
                            label: member.role.label.toUpperCase(),
                            color: posColors.info,
                            bgColor: posColors.infoContainer,
                          ),
                          if (isSelected) ...[
                            const SizedBox(width: AppSpacing.xs),
                            _StatusBadge(
                              label: 'ON SHIFT',
                              color: posColors.success,
                              bgColor: posColors.successContainer,
                            ),
                          ] else if (!member.isActive) ...[
                            const SizedBox(width: AppSpacing.xs),
                            _StatusBadge(
                              label: 'INACTIVE',
                              color: posColors.danger,
                              bgColor: posColors.dangerContainer,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Branch: $branchName • ${member.hasPin ? 'PIN Protected' : 'No PIN'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (!isSelected && member.isActive)
                            FilledButton.tonalIcon(
                              onPressed: () =>
                                  _switchCashier(context, member),
                              icon: const Icon(Icons.swap_horiz_rounded,
                                  size: 18),
                              label: const Text('Switch Cashier'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showStaffForm(context, existing: member),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _switchCashier(
    BuildContext context,
    StaffMember member,
  ) async {
    if (member.hasPin) {
      final pinCtrl = TextEditingController();
      String? pinError;
      final verified = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) => AlertDialog(
            title: Text(
              'Enter PIN for ${member.fullName}',
              style: Theme.of(dialogCtx).textTheme.titleLarge,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pinError != null) ...[
                  PosErrorBanner(message: pinError!),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Staff PIN',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                ),
              ],
            ),
            actions: [
              OutlinedButton(
                style: AppTheme.cancelButtonStyle(dialogCtx),
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (pinCtrl.text.trim() != member.pin) {
                    setDialogState(() => pinError = 'Incorrect PIN.');
                    return;
                  }
                  Navigator.of(dialogCtx).pop(true);
                },
                child: const Text('Unlock'),
              ),
            ],
          ),
        ),
      );
      pinCtrl.dispose();
      if (verified != true || !context.mounted) return;
    }

    await context.read<StaffBranchCubit>().setActiveStaff(member.id);
    if (!context.mounted) return;
    PosFeedback.showSuccess(
      context,
      'Active cashier switched to ${member.fullName}.',
    );
  }

  Future<void> _showStaffForm(
    BuildContext context, {
    StaffMember? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.fullName ?? '');
    final pinCtrl = TextEditingController(text: existing?.pin ?? '');
    var role = existing?.role ?? StaffRole.cashier;
    var branchId = existing?.branchId ??
        (state.branches.isNotEmpty ? state.branches.first.id : 'main');
    var isActive = existing?.isActive ?? true;
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Add Staff Member' : 'Edit Staff Member',
            style: Theme.of(dialogCtx).textTheme.titleLarge,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null) ...[
                  PosErrorBanner(message: error!),
                  const SizedBox(height: AppSpacing.sm),
                ],
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    hintText: 'e.g. Rudo Chiyangwa',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<StaffRole>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: StaffRole.values
                      .map(
                        (r) => DropdownMenuItem(
                          value: r,
                          child: Text(r.label),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => role = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: state.branches.any((b) => b.id == branchId)
                      ? branchId
                      : (state.branches.isNotEmpty
                          ? state.branches.first.id
                          : 'main'),
                  decoration:
                      const InputDecoration(labelText: 'Assigned Branch'),
                  items: state.branches
                      .map(
                        (b) => DropdownMenuItem(
                          value: b.id,
                          child: Text(b.name),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => branchId = v);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: '4-6 Digit PIN (Optional)',
                    hintText: 'Leave blank for no PIN',
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Staff Active'),
                  value: isActive,
                  onChanged: existing?.id == 'owner'
                      ? null
                      : (v) => setDialogState(() => isActive = v),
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
                final name = nameCtrl.text.trim();
                final pin = pinCtrl.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => error = 'Full name is required.');
                  return;
                }
                if (pin.isNotEmpty && pin.length < 4) {
                  setDialogState(
                    () => error = 'PIN must be 4-6 digits or left blank.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && context.mounted) {
      await context.read<StaffBranchCubit>().saveStaffMember(
            existing: existing,
            fullName: nameCtrl.text,
            branchId: branchId,
            role: role,
            pin: pinCtrl.text,
            clearPin: pinCtrl.text.trim().isEmpty,
            isActive: isActive,
          );
      if (!context.mounted) return;
      PosFeedback.showSuccess(
        context,
        existing == null ? 'Staff member added.' : 'Staff member updated.',
      );
    }

    nameCtrl.dispose();
    pinCtrl.dispose();
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.color,
    required this.bgColor,
  });

  final String label;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}
