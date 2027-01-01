import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/hustle_pos_wordmark.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/backup_restore_page.dart';
import 'package:hustle_pos/core/widgets/cloud_account_page.dart';
import 'package:hustle_pos/core/widgets/pos_about_dialog.dart';
import 'package:hustle_pos/core/widgets/pos_splash_screen.dart';
import 'package:hustle_pos/core/widgets/welcome_choice_screen.dart';
import 'package:hustle_pos/features/admin/presentation/screens/admin_portal_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hustle_pos/features/business_setup/data/business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/data/sqlite_business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_cubit.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_state.dart';
import 'package:hustle_pos/features/business_setup/presentation/screens/business_setup_screen.dart';
import 'package:hustle_pos/features/expenses/data/expenses_repository.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/screens/expenses_screen.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/cubit/groceries_cubit.dart';
import 'package:hustle_pos/features/groceries/inventory/presentation/screens/groceries_screen.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:hustle_pos/features/pos_core/checkout/presentation/screens/checkout_screen.dart';
import 'package:hustle_pos/features/pos_core/home/presentation/screens/pos_home_dashboard.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/cubit/sales_history_cubit.dart';
import 'package:hustle_pos/features/pos_core/sales_history/presentation/screens/sales_history_screen.dart';
import 'package:hustle_pos/features/reports/audit_trail/data/audit_trail_repository.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/cubit/audit_trail_cubit.dart';
import 'package:hustle_pos/features/reports/audit_trail/presentation/screens/audit_trail_screen.dart';

Future<bool> _isSqliteAvailable() async {
  try {
    await AppDatabase.instance.database.timeout(const Duration(seconds: 3));
    return true;
  } catch (e) {
    debugPrint(
      'SQLite unavailable on this platform ($e). '
      'Falling back to in-memory storage. '
      'Add sqflite_common_ffi for Windows/Linux desktop persistence.',
    );
    return false;
  }
}

class HustlePosApp extends StatefulWidget {
  const HustlePosApp({
    super.key,
    this.initialThemeMode = ThemeMode.system,
    this.splashDuration = const Duration(milliseconds: 2500),
    this.setupRepository,
    this.groceryRepository,
    this.salesRepository,
    this.expensesRepository,
    this.auditTrailRepository,
  });

  final ThemeMode initialThemeMode;
  final Duration splashDuration;
  final BusinessSetupRepository? setupRepository;
  final GroceryRepository? groceryRepository;
  final SalesRepository? salesRepository;
  final ExpensesRepository? expensesRepository;
  final AuditTrailRepository? auditTrailRepository;

  @override
  State<HustlePosApp> createState() => _HustlePosAppState();
}

class _HustlePosAppState extends State<HustlePosApp> {
  late ThemeMode _themeMode;
  bool _splashComplete = false;
  bool _reposReady = false;
  bool _welcomeDismissed = false;
  BusinessSetupRepository? _setupRepository;
  GroceryRepository? _groceryRepository;
  SalesRepository? _salesRepository;
  ExpensesRepository? _expensesRepository;
  AuditTrailRepository? _auditTrailRepository;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
    _initReposAndSplash();
  }

  Future<void> _initReposAndSplash() async {
    final hasInjectedRepos = widget.setupRepository != null ||
        widget.groceryRepository != null ||
        widget.salesRepository != null ||
        widget.expensesRepository != null ||
        widget.auditTrailRepository != null;

    if (!hasInjectedRepos) {
      await SupabaseService.instance.initializeIfConfigured();
      CloudSyncService.instance.startAutoSync();
    }

    final useSqlite = hasInjectedRepos ? false : await _isSqliteAvailable();
    final groceryRepo = widget.groceryRepository ??
        (useSqlite ? SqliteGroceryRepository() : InMemoryGroceryRepository());
    final salesRepo = widget.salesRepository ??
        (useSqlite
            ? SqliteSalesRepository()
            : InMemorySalesRepository(groceryRepository: groceryRepo));
    final expensesRepo = widget.expensesRepository ??
        (useSqlite ? SqliteExpensesRepository() : InMemoryExpensesRepository());
    final setupRepo = widget.setupRepository ??
        (useSqlite
            ? SqliteBusinessSetupRepository()
            : InMemoryBusinessSetupRepository());
    final auditRepo = widget.auditTrailRepository ??
        (useSqlite
            ? SqliteAuditTrailRepository()
            : InMemoryAuditTrailRepository(
                salesRepository: salesRepo,
                expensesRepository: expensesRepo,
                groceryRepository: groceryRepo,
              ));

    if (mounted) {
      setState(() {
        _setupRepository = setupRepo;
        _groceryRepository = groceryRepo;
        _salesRepository = salesRepo;
        _expensesRepository = expensesRepo;
        _auditTrailRepository = auditRepo;
        _reposReady = true;
      });
    }

    await Future<void>.delayed(widget.splashDuration);
    if (mounted) {
      setState(() => _splashComplete = true);
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HustlePOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
      home: !_reposReady
          ? const PosSplashScreen()
          : MultiBlocProvider(
              providers: [
                BlocProvider(
                  create: (_) =>
                      BusinessSetupCubit(repository: _setupRepository!)..load(),
                ),
                BlocProvider(
                  create: (_) =>
                      GroceriesCubit(repository: _groceryRepository!)..load(),
                ),
                BlocProvider(
                  create: (_) =>
                      CheckoutCubit(salesRepository: _salesRepository!),
                ),
                BlocProvider(
                  create: (_) =>
                      SalesHistoryCubit(salesRepository: _salesRepository!)
                        ..load(),
                ),
                BlocProvider(
                  create: (_) =>
                      ExpensesCubit(repository: _expensesRepository!)..load(),
                ),
                BlocProvider(
                  create: (_) =>
                      AuditTrailCubit(repository: _auditTrailRepository!)
                        ..load(),
                ),
              ],
              child: BlocBuilder<BusinessSetupCubit, BusinessSetupState>(
                builder: (context, state) {
                  if (!_splashComplete ||
                      state.status == BusinessSetupStatus.initial ||
                      state.status == BusinessSetupStatus.loading) {
                    return const PosSplashScreen();
                  }

                  if (state.status != BusinessSetupStatus.completed) {
                    if (!_welcomeDismissed &&
                        SupabaseService.instance.isReady &&
                        SupabaseService.instance.currentUser == null) {
                      return WelcomeChoiceScreen(
                        onContinueOffline: () =>
                            setState(() => _welcomeDismissed = true),
                      );
                    }
                    return const BusinessSetupScreen();
                  }

                  return _PosHomeShell(
                    profile: state.profile,
                    onToggleTheme: _toggleTheme,
                    onEditModules: () =>
                        context.read<BusinessSetupCubit>().reopenSetup(),
                  );
                },
              ),
            ),
    );
  }
}

enum _NavSection {
  pos('POS'),
  modules('MODULES'),
  finance('FINANCE & REPORTS');

  const _NavSection(this.label);
  final String label;
}

class _NavDestination {
  const _NavDestination({
    required this.index,
    required this.section,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final int index;
  final _NavSection section;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _PosHomeShell extends StatefulWidget {
  const _PosHomeShell({
    required this.profile,
    required this.onToggleTheme,
    required this.onEditModules,
  });

  final BusinessProfile profile;
  final VoidCallback onToggleTheme;
  final VoidCallback onEditModules;

  @override
  State<_PosHomeShell> createState() => _PosHomeShellState();
}

class _PosHomeShellState extends State<_PosHomeShell> {
  int _activeTab = 0;
  bool _isPlatformAdmin = false;
  String? _cloudUserEmail;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _refreshAuthState();
    if (SupabaseService.instance.isReady) {
      _authSub = SupabaseService.instance.client.auth.onAuthStateChange
          .listen((_) => _refreshAuthState());
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshAuthState() async {
    final email = SupabaseService.instance.currentUser?.email;
    final isAdmin = await SupabaseService.instance.isPlatformAdmin();
    if (!mounted) return;
    if (isAdmin != _isPlatformAdmin || email != _cloudUserEmail) {
      setState(() {
        _isPlatformAdmin = isAdmin;
        _cloudUserEmail = email;
      });
    }
  }

  List<_NavDestination> _destinations(bool hasGroceries) {
    return [
      const _NavDestination(
        index: 0,
        section: _NavSection.pos,
        label: 'Home',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
      ),
      const _NavDestination(
        index: 1,
        section: _NavSection.pos,
        label: 'Checkout',
        icon: Icons.point_of_sale_outlined,
        selectedIcon: Icons.point_of_sale,
      ),
      if (hasGroceries)
        const _NavDestination(
          index: 2,
          section: _NavSection.modules,
          label: 'Groceries',
          icon: Icons.shopping_basket_outlined,
          selectedIcon: Icons.shopping_basket,
        ),
      const _NavDestination(
        index: 3,
        section: _NavSection.finance,
        label: 'Sales',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long,
      ),
      const _NavDestination(
        index: 4,
        section: _NavSection.finance,
        label: 'Expenses',
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet,
      ),
      const _NavDestination(
        index: 5,
        section: _NavSection.finance,
        label: 'Audit Trail',
        icon: Icons.fact_check_outlined,
        selectedIcon: Icons.fact_check,
      ),
    ];
  }

  void _selectTab(int tabIndex) {
    if (tabIndex == 3) {
      context.read<SalesHistoryCubit>().load();
    } else if (tabIndex == 5) {
      context.read<AuditTrailCubit>().load();
    }
    setState(() => _activeTab = tabIndex);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasGroceries =
        widget.profile.enabledModules.contains(BusinessModule.groceries);
    final destinations = _destinations(hasGroceries);
    final isMobile = context.isMobile;
    final isDesktop = context.isDesktop;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: const HustlePosWordmark(fontSize: 26),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      drawer: isMobile
          ? _PosDrawer(
              profile: widget.profile,
              destinations: destinations,
              activeTab: _activeTab,
              isPlatformAdmin: _isPlatformAdmin,
              cloudUserEmail: _cloudUserEmail,
              onSelect: (index) {
                Navigator.of(context).pop();
                _selectTab(index);
              },
              onEditModules: () {
                Navigator.of(context).pop();
                widget.onEditModules();
              },
            )
          : null,
      body: SafeArea(
        top: false,
        child: Row(
          children: [
            if (!isMobile)
              _PosSidebar(
                profile: widget.profile,
                extended: isDesktop,
                destinations: destinations,
                activeTab: _activeTab,
                isPlatformAdmin: _isPlatformAdmin,
                cloudUserEmail: _cloudUserEmail,
                onSelect: _selectTab,
                onEditModules: widget.onEditModules,
              ),
            Expanded(
              child: switch (_activeTab) {
                1 => CheckoutScreen(profile: widget.profile),
                2 when hasGroceries => GroceriesScreen(
                    zigRatePerUsd: widget.profile.zigRatePerUsd,
                    shopName: widget.profile.businessName,
                  ),
                3 => SalesHistoryScreen(profile: widget.profile),
                4 => ExpensesScreen(profile: widget.profile),
                5 => AuditTrailScreen(shopName: widget.profile.businessName),
                _ => PosHomeDashboard(
                    profile: widget.profile,
                    onNavigate: _selectTab,
                    onEditModules: widget.onEditModules,
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PosSidebar extends StatelessWidget {
  const _PosSidebar({
    required this.profile,
    required this.extended,
    required this.destinations,
    required this.activeTab,
    required this.isPlatformAdmin,
    this.cloudUserEmail,
    required this.onSelect,
    required this.onEditModules,
  });

  final BusinessProfile profile;
  final bool extended;
  final List<_NavDestination> destinations;
  final int activeTab;
  final bool isPlatformAdmin;
  final String? cloudUserEmail;
  final ValueChanged<int> onSelect;
  final VoidCallback onEditModules;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final posColors = context.posColors;

    return Container(
      width: extended ? 210 : 76,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          right: BorderSide(color: colorScheme.outline),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? AppSpacing.sm : AppSpacing.xs,
              vertical: AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: Image.asset(
                      'assets/image/logo_icon.png',
                      width: extended ? 52 : 40,
                      height: extended ? 52 : 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                if (extended && profile.businessName.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    onTap: () => CloudAccountPage.show(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              profile.businessName,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.xs),
              children: _buildGroupedSidebarItems(context, colorScheme, posColors),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (extended)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xxs,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'SYSTEM',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                      ),
                    ),
                  ),
                _SidebarActionTile(
                  extended: extended,
                  icon: Icons.tune,
                  label: 'Modules',
                  onTap: onEditModules,
                ),
                _SidebarActionTile(
                  extended: extended,
                  icon: Icons.account_circle_outlined,
                  label: 'Account',
                  subtitle: cloudUserEmail,
                  onTap: () => CloudAccountPage.show(context),
                ),
                _SidebarActionTile(
                  extended: extended,
                  icon: Icons.backup_outlined,
                  label: 'Backup',
                  onTap: () => BackupRestorePage.show(context),
                ),
                if (isPlatformAdmin)
                  _SidebarActionTile(
                    extended: extended,
                    icon: Icons.admin_panel_settings_outlined,
                    label: 'Admin',
                    onTap: () => AdminPortalPage.show(context),
                  ),
                _SidebarActionTile(
                  extended: extended,
                  icon: Icons.info_outline,
                  label: 'About',
                  onTap: () => PosAboutDialog.show(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildGroupedSidebarItems(
    BuildContext context,
    ColorScheme colorScheme,
    PosThemeExtension posColors,
  ) {
    final widgets = <Widget>[];
    for (final section in _NavSection.values) {
      final sectionItems =
          destinations.where((d) => d.section == section).toList();
      if (sectionItems.isEmpty) continue;

      if (extended) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.xxs,
            ),
            child: Text(
              section.label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
            ),
          ),
        );
      } else if (widgets.isNotEmpty) {
        widgets.add(const Divider(height: AppSpacing.sm));
      }

      for (final dest in sectionItems) {
        final isSelected = dest.index == activeTab;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
            child: Material(
              color: isSelected
                  ? posColors.successContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                onTap: () => onSelect(dest.index),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: extended ? AppSpacing.sm : 0,
                    vertical: AppSpacing.sm,
                  ),
                  child: extended
                      ? Row(
                          children: [
                            Icon(
                              isSelected ? dest.selectedIcon : dest.icon,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                dest.label,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      color: isSelected
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                    ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSelected ? dest.selectedIcon : dest.icon,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dest.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                              overflow: TextOverflow.ellipsis,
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
    return widgets;
  }
}

class _SidebarActionTile extends StatelessWidget {
  const _SidebarActionTile({
    required this.extended,
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  final bool extended;
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: extended ? AppSpacing.sm : 0,
          vertical: AppSpacing.xs,
        ),
        child: extended
            ? Row(
                children: [
                  Icon(icon, color: colorScheme.onSurfaceVariant, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: colorScheme.onSurfaceVariant, size: 20),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
      ),
    );
  }
}

class _PosDrawer extends StatelessWidget {
  const _PosDrawer({
    required this.profile,
    required this.destinations,
    required this.activeTab,
    required this.isPlatformAdmin,
    this.cloudUserEmail,
    required this.onSelect,
    required this.onEditModules,
  });

  final BusinessProfile profile;
  final List<_NavDestination> destinations;
  final int activeTab;
  final bool isPlatformAdmin;
  final String? cloudUserEmail;
  final ValueChanged<int> onSelect;
  final VoidCallback onEditModules;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final posColors = context.posColors;

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: AppSpacing.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Image.asset(
                        'assets/image/logo_icon.png',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const HustlePosWordmark(fontSize: 22),
                  if (profile.businessName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    InkWell(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      onTap: () {
                        Navigator.of(context).pop();
                        CloudAccountPage.show(context);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                profile.businessName,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.xs),
                children: [
                  for (final section in _NavSection.values) ...[
                    if (destinations.any((d) => d.section == section)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          AppSpacing.sm,
                          AppSpacing.sm,
                          AppSpacing.xxs,
                        ),
                        child: Text(
                          section.label,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                        ),
                      ),
                      ...destinations
                          .where((d) => d.section == section)
                          .map((dest) {
                        final isSelected = dest.index == activeTab;
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor: posColors.successContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                          ),
                          leading: Icon(
                            isSelected ? dest.selectedIcon : dest.icon,
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                          title: Text(
                            dest.label,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: isSelected
                                      ? colorScheme.primary
                                      : colorScheme.onSurface,
                                ),
                          ),
                          onTap: () => onSelect(dest.index),
                        );
                      }),
                    ],
                  ],
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                      AppSpacing.xxs,
                    ),
                    child: Text(
                      'SYSTEM',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                    ),
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.tune),
                    title: const Text('Configure Modules'),
                    onTap: onEditModules,
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.account_circle_outlined),
                    title: const Text('Account & Profile'),
                    subtitle: Text(
                      cloudUserEmail ?? 'Not signed in',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      CloudAccountPage.show(context);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Backup & Restore'),
                    onTap: () {
                      Navigator.of(context).pop();
                      BackupRestorePage.show(context);
                    },
                  ),
                  if (isPlatformAdmin)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.admin_panel_settings_outlined),
                      title: const Text('Admin Portal'),
                      onTap: () {
                        Navigator.of(context).pop();
                        AdminPortalPage.show(context);
                      },
                    ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.info_outline),
                    title: const Text('About HustlePOS'),
                    onTap: () {
                      Navigator.of(context).pop();
                      PosAboutDialog.show(context);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
