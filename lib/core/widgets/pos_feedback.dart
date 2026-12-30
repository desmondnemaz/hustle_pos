import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';

/// Shared confirmation dialogs, inline error banners, and toast feedback
/// used across all HustlePOS modules.
abstract final class PosFeedback {
  /// Shows a standardized confirmation dialog with a red Cancel button.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final posColors = dialogContext.posColors;
        final accentColor =
            isDestructive ? posColors.danger : posColors.success;
        final badgeBg = isDestructive
            ? posColors.dangerContainer
            : posColors.successContainer;

        return AlertDialog(
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Icon(
                  isDestructive
                      ? Icons.warning_amber_rounded
                      : Icons.help_outline_rounded,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(dialogContext).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: Theme.of(dialogContext).textTheme.bodyLarge,
          ),
          actions: [
            OutlinedButton(
              style: AppTheme.cancelButtonStyle(dialogContext),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancelLabel),
            ),
            FilledButton(
              style: isDestructive
                  ? FilledButton.styleFrom(
                      backgroundColor: posColors.danger,
                      foregroundColor: Colors.white,
                    )
                  : null,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  /// Displays a floating success notification with a green tick icon.
  static void showSuccess(BuildContext context, String message) {
    final posColors = context.posColors;
    _showSnackBar(
      context,
      message: message,
      icon: Icons.check_circle,
      foreground: posColors.success,
      background: posColors.successContainer,
      borderColor: posColors.success,
    );
  }

  /// Displays a floating error notification with a red error icon.
  static void showError(BuildContext context, String message) {
    final posColors = context.posColors;
    _showSnackBar(
      context,
      message: message,
      icon: Icons.error_outline,
      foreground: posColors.danger,
      background: posColors.dangerContainer,
      borderColor: posColors.danger,
    );
  }

  static void _showSnackBar(
    BuildContext context, {
    required String message,
    required IconData icon,
    required Color foreground,
    required Color background,
    required Color borderColor,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            side: BorderSide(color: borderColor),
          ),
          content: Row(
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}

/// Reusable inline error feedback banner for forms and screens.
class PosErrorBanner extends StatelessWidget {
  const PosErrorBanner({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    return Container(
      width: double.infinity,
      padding: AppSpacing.cardPadding,
      decoration: BoxDecoration(
        color: posColors.dangerContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: posColors.danger),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: posColors.danger),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: posColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
