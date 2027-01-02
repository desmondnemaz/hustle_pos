import 'package:flutter/material.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/cloud_account_page.dart';
import 'package:hustle_pos/features/admin/presentation/screens/admin_portal_page.dart';

/// First-time welcome choice letting new users either proceed offline without
/// an account, register/sign in as a Shop Owner, or sign in as Platform Admin.
class WelcomeChoiceScreen extends StatelessWidget {
  const WelcomeChoiceScreen({
    super.key,
    required this.onContinueOffline,
  });

  final VoidCallback onContinueOffline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final posColors = context.posColors;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      child: Image.asset(
                        'assets/image/logo_icon.png',
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Center(child: HustlePosWordmark(fontSize: 30)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Choose how you want to get started',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: posColors.successContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                ),
                                child: Icon(
                                  Icons.offline_bolt_outlined,
                                  color: posColors.success,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Use Offline (No Account)',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Start selling immediately for free on this device. You can register for Cloud Sync anytime later.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          FilledButton.icon(
                            onPressed: onContinueOffline,
                            icon: const Icon(Icons.arrow_forward_rounded),
                            label: const Text('Proceed Without Account'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: AppSpacing.cardPadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: posColors.infoContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                ),
                                child: Icon(
                                  Icons.storefront_outlined,
                                  color: posColors.info,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Shop Owner Account',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Register your shop for Cloud Backup & Sync, or sign in to restore your existing shop.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await CloudAccountPage.show(context);
                              if (SupabaseService.instance.isReady &&
                                  SupabaseService.instance.currentUser !=
                                      null) {
                                onContinueOffline();
                              }
                            },
                            icon: const Icon(Icons.cloud_outlined),
                            label: const Text('Sign In / Register Shop'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => AdminPortalPage.show(context),
                      icon: const Icon(
                        Icons.admin_panel_settings_outlined,
                        size: 18,
                      ),
                      label: const Text('Platform Admin Sign In'),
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
}
