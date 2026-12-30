import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_state.dart';
import 'package:hustle_pos/features/business_setup/presentation/widgets/module_toggle_card.dart';

const List<String> _stepLabels = [
  'Business',
  'Modules',
  'Currency',
];

/// Stepped onboarding & module configuration screen for HustlePOS.
class BusinessSetupScreen extends StatefulWidget {
  const BusinessSetupScreen({super.key});

  @override
  State<BusinessSetupScreen> createState() => _BusinessSetupScreenState();
}

class _BusinessSetupScreenState extends State<BusinessSetupScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _rateController;
  int _currentStep = 0;
  String? _stepError;

  @override
  void initState() {
    super.initState();
    final profile = context.read<BusinessSetupCubit>().state.profile;
    _nameController = TextEditingController(text: profile.businessName);
    _rateController = TextEditingController(
      text: profile.zigRatePerUsd.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  void _handleNext(BusinessSetupCubit cubit, BusinessProfile profile) {
    if (_currentStep == 0) {
      if (profile.businessName.trim().isEmpty) {
        setState(() {
          _stepError = 'Please enter your shop or business name to continue.';
        });
        return;
      }
      setState(() {
        _stepError = null;
        _currentStep = 1;
      });
      return;
    }

    if (_currentStep == 1) {
      if (profile.enabledModules.isEmpty) {
        setState(() {
          _stepError = 'Select at least one business module to continue.';
        });
        return;
      }
      setState(() {
        _stepError = null;
        _currentStep = 2;
      });
      return;
    }

    setState(() => _stepError = null);
    cubit.completeSetup();
  }

  void _handleBack() {
    if (_currentStep == 0) return;
    setState(() {
      _stepError = null;
      _currentStep -= 1;
    });
  }

  void _jumpToStep(int step, BusinessProfile profile) {
    if (step == _currentStep) return;
    if (step < _currentStep) {
      setState(() {
        _stepError = null;
        _currentStep = step;
      });
      return;
    }

    if (step >= 1 && profile.businessName.trim().isEmpty) {
      setState(() {
        _stepError = 'Please enter your shop or business name to continue.';
      });
      return;
    }

    if (step >= 2 && profile.enabledModules.isEmpty) {
      setState(() {
        _stepError = 'Select at least one business module to continue.';
      });
      return;
    }

    setState(() {
      _stepError = null;
      _currentStep = step;
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BusinessSetupCubit, BusinessSetupState>(
      builder: (context, state) {
        final cubit = context.read<BusinessSetupCubit>();
        final posColors = context.posColors;
        final profile = state.profile;
        final isSaving = state.status == BusinessSetupStatus.saving;
        final errorMessage = _stepError ?? state.errorMessage;
        final isLastStep = _currentStep == _stepLabels.length - 1;

        return PopScope(
          canPop: _currentStep == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _currentStep > 0) {
              _handleBack();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              toolbarHeight: 76,
              leading: _currentStep > 0
                  ? IconButton(
                      tooltip: 'Previous step',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: isSaving ? null : _handleBack,
                    )
                  : null,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: HustlePosWordmark(
                  fontSize: context.responsiveValue(
                    mobile: 26,
                    tablet: 30,
                    desktop: 34,
                  ),
                ),
              ),
            actions: [
              if (context.screenWidth >= 320)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.md),
                  child: Chip(
                    label: Text(
                      'Step ${_currentStep + 1} of ${_stepLabels.length}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: posColors.usdColor,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    backgroundColor: posColors.usdContainer,
                    side: BorderSide.none,
                  ),
                ),
            ],
          ),
          body: PosAdaptiveSplitView(
            primary: SingleChildScrollView(
              padding: context.responsivePagePadding,
              child: ResponsiveMaxWidth(
                maxWidth: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StepProgressBar(
                    currentStep: _currentStep,
                    onStepTap: (step) => _jumpToStep(step, profile),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (errorMessage != null) ...[
                    PosErrorBanner(message: errorMessage),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_currentStep == 0)
                    _BusinessDetailsStep(
                      nameController: _nameController,
                      profile: profile,
                      onNameChanged: (value) {
                        if (_stepError != null) {
                          setState(() => _stepError = null);
                        }
                        cubit.updateBusinessName(value);
                      },
                    )
                  else if (_currentStep == 1)
                    _ModulesStep(
                      profile: profile,
                      onToggleModule: (module) {
                        if (_stepError != null) {
                          setState(() => _stepError = null);
                        }
                        cubit.toggleModule(module);
                      },
                    )
                  else
                    _CurrencyStep(
                      profile: profile,
                      rateController: _rateController,
                      onCurrencyChanged: cubit.updatePrimaryCurrency,
                      onRateChanged: cubit.updateZigRate,
                    ),
                ],
              ),
              ),
            ),
            secondary: _SetupSummaryPane(
              profile: profile,
              currentStep: _currentStep,
              isLastStep: isLastStep,
              isSaving: isSaving,
              onBack: _currentStep > 0 ? _handleBack : null,
              onNext: () => _handleNext(cubit, profile),
            ),
            mobileBottomBar: Container(
              padding: AppSpacing.pagePaddingMobile,
              decoration: BoxDecoration(
                color: posColors.utilityBar,
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    if (_currentStep > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          style: AppTheme.cancelButtonStyle(context).copyWith(
                            foregroundColor: const WidgetStatePropertyAll(
                              Color(0xFFFCA5A5),
                            ),
                            side: const WidgetStatePropertyAll(
                              BorderSide(color: Color(0xFFF87171)),
                            ),
                          ),
                          onPressed: isSaving ? null : _handleBack,
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Back'),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ] else
                      Expanded(
                        child: Text(
                          'Step 1 of ${_stepLabels.length}',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: posColors.utilityBarForeground,
                                  ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    Expanded(
                      child: FilledButton(
                        onPressed: isSaving
                            ? null
                            : () => _handleNext(cubit, profile),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(isLastStep ? 'Start Selling' : 'Continue'),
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
      },
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({
    required this.currentStep,
    required this.onStepTap,
  });

  final int currentStep;
  final ValueChanged<int> onStepTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final posColors = context.posColors;

    return Row(
      children: List.generate(_stepLabels.length, (index) {
        final isActive = index == currentStep;
        final isCompleted = index < currentStep;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: index < _stepLabels.length - 1 ? AppSpacing.xs : 0,
            ),
            child: InkWell(
              onTap: () => onStepTap(index),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.isMobile ? AppSpacing.xs : AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? posColors.successContainer
                      : colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: isActive || isCompleted
                        ? colorScheme.primary
                        : colorScheme.outline,
                    width: isActive ? 2 : 1,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isCompleted ? Icons.check_circle : Icons.circle,
                        size: isCompleted ? 16 : 8,
                        color: isActive || isCompleted
                            ? colorScheme.primary
                            : colorScheme.outline,
                      ),
                      const SizedBox(width: AppSpacing.xxs),
                      Text(
                        context.isMobile
                            ? _stepLabels[index]
                            : '${index + 1}. ${_stepLabels[index]}',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontSize: context.isMobile ? 12 : null,
                              color: isActive || isCompleted
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _BusinessDetailsStep extends StatelessWidget {
  const _BusinessDetailsStep({
    required this.nameController,
    required this.profile,
    required this.onNameChanged,
  });

  final TextEditingController nameController;
  final BusinessProfile profile;
  final ValueChanged<String> onNameChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Set up your ',
          accent: 'shop',
          subtitle: 'Enter your shop or business name.',
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shop or Business Name',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: nameController,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Kudzai Tuckshop',
                  ),
                  onChanged: onNameChanged,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ModulesStep extends StatelessWidget {
  const _ModulesStep({
    required this.profile,
    required this.onToggleModule,
  });

  final BusinessProfile profile;
  final ValueChanged<BusinessModule> onToggleModule;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Choose Business ',
          accent: 'Modules',
          subtitle:
              'Select one or more modules. POS Core, Expenses & Reports are always included.',
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 560;
            if (!isWide) {
              return Column(
                children: BusinessModule.values.map((module) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ModuleToggleCard(
                      module: module,
                      isSelected: profile.enabledModules.contains(module),
                      onTap: () => onToggleModule(module),
                    ),
                  );
                }).toList(),
              );
            }

            final itemWidth = (constraints.maxWidth - AppSpacing.sm) / 2;
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: BusinessModule.values.map((module) {
                return SizedBox(
                  width: itemWidth,
                  child: ModuleToggleCard(
                    module: module,
                    isSelected: profile.enabledModules.contains(module),
                    onTap: () => onToggleModule(module),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _CurrencyStep extends StatelessWidget {
  const _CurrencyStep({
    required this.profile,
    required this.rateController,
    required this.onCurrencyChanged,
    required this.onRateChanged,
  });

  final BusinessProfile profile;
  final TextEditingController rateController;
  final ValueChanged<CurrencyCode> onCurrencyChanged;
  final ValueChanged<double> onRateChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Dual-Currency ',
          accent: 'Defaults',
          subtitle: 'Set your primary display currency and daily ZiG rate.',
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: AppSpacing.cardPadding,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 460;

                final currencyPicker = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Primary Currency',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    SegmentedButton<CurrencyCode>(
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        selectedForegroundColor:
                            Theme.of(context).colorScheme.onPrimaryContainer,
                        minimumSize: const Size(0, 48),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: CurrencyCode.usd,
                          label: Text('USD (\$)'),
                        ),
                        ButtonSegment(
                          value: CurrencyCode.zig,
                          label: Text('ZiG'),
                        ),
                      ],
                      selected: {profile.primaryCurrency},
                      onSelectionChanged: (selection) =>
                          onCurrencyChanged(selection.first),
                    ),
                  ],
                );

                final rateInput = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'ZiG per 1 USD',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    TextField(
                      controller: rateController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        prefixText: 'ZiG ',
                        hintText: '27.00',
                      ),
                      onChanged: (value) {
                        final parsed = double.tryParse(value.trim());
                        if (parsed != null) {
                          onRateChanged(parsed);
                        }
                      },
                    ),
                  ],
                );

                if (!isWide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      currencyPicker,
                      const SizedBox(height: AppSpacing.md),
                      rateInput,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: currencyPicker),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: rateInput),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.accent,
    required this.subtitle,
  });

  final String title;
  final String accent;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final headingStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: title,
                style: headingStyle?.copyWith(color: colorScheme.onSurface),
              ),
              TextSpan(
                text: accent,
                style: headingStyle?.copyWith(color: colorScheme.primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

class _SetupSummaryPane extends StatelessWidget {
  const _SetupSummaryPane({
    required this.profile,
    required this.currentStep,
    required this.isLastStep,
    required this.isSaving,
    required this.onBack,
    required this.onNext,
  });

  final BusinessProfile profile;
  final int currentStep;
  final bool isLastStep;
  final bool isSaving;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final shopTitle = profile.businessName.trim().isEmpty
        ? 'Your Shop'
        : profile.businessName.trim();

    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: AppSpacing.pagePaddingTablet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Setup Summary', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.md),
          Text(
            shopTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: posColors.success,
                ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Always Included',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          const Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              Chip(label: Text('POS Core')),
              Chip(label: Text('Expenses')),
              Chip(label: Text('Reports')),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Enabled Modules (${profile.enabledModules.length})',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: profile.enabledModules.isEmpty
                ? Text(
                    'Select at least one module on the left.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: posColors.danger),
                  )
                : ListView(
                    children: profile.enabledModules.map((m) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(m.icon, color: posColors.success),
                        title: Text(m.title),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Primary: ${profile.primaryCurrency.code}  •  1 USD = ZiG ${profile.zigRatePerUsd.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (onBack != null) ...[
                OutlinedButton(
                  style: AppTheme.cancelButtonStyle(context),
                  onPressed: isSaving ? null : onBack,
                  child: const Text('Back'),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: isSaving ? null : onNext,
                  child: Text(isLastStep ? 'Start Selling' : 'Continue'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
