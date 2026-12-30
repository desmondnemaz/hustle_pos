import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/features/admin/presentation/screens/admin_portal_page.dart';

/// Displays HustlePOS version and developer credits.
class PosAboutDialog extends StatelessWidget {
  const PosAboutDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const PosAboutDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: HustlePosWordmark(fontSize: 24)),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Version 1.0.0',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: posColors.usdColor,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Offline-first, dual-currency (USD & ZiG) Point of Sale and business management system.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Developed By',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 2),
            Text(
              'Codegraspers Technologies',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: posColors.success,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Developer',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 2),
            Text(
              'Desmond Lincoln Nemaunga',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            AdminPortalPage.show(context);
          },
          icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
          label: const Text('Admin Portal'),
        ),
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
