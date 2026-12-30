import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/utils/responsive.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_cubit.dart';
import 'package:hustle_pos/features/expenses/presentation/cubit/expenses_state.dart';
import 'package:hustle_pos/features/expenses/presentation/widgets/add_expense_dialog.dart';
import 'package:intl/intl.dart';

/// Displays recorded shop expenses with category filtering and quick entry.
class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({
    super.key,
    required this.profile,
  });

  final BusinessProfile profile;

  Future<void> _addExpense(BuildContext context) async {
    final cubit = context.read<ExpensesCubit>();
    final input = await AddExpenseDialog.show(
      context,
      initialCurrency: profile.primaryCurrency,
    );
    if (input == null) return;

    await cubit.addExpense(
      category: input.category,
      description: input.description,
      currency: input.currency,
      amount: input.amount,
      zigRatePerUsd: profile.zigRatePerUsd,
      paymentMethod: input.paymentMethod,
    );
    if (context.mounted) {
      PosFeedback.showSuccess(
        context,
        'Expense "${input.description}" recorded.',
      );
    }
  }

  Future<void> _deleteExpense(BuildContext context, Expense expense) async {
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Delete Expense',
      message: 'Remove "${expense.description}" from expenses?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    await context.read<ExpensesCubit>().deleteExpense(expense.id);
    if (context.mounted) {
      PosFeedback.showSuccess(context, 'Expense deleted.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;

    return BlocBuilder<ExpensesCubit, ExpensesState>(
      builder: (context, state) {
        final cubit = context.read<ExpensesCubit>();
        final expenses = state.filteredExpenses;

        return ResponsiveMaxWidth(
          maxWidth: 1000,
          child: Padding(
            padding: context.responsivePagePadding,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Shop ',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          TextSpan(
                            text: 'Expenses',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _addExpense(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Expense'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _ExpenseSummaryCard(
                    label: "Today's Expenses",
                    value: '\$${state.todayTotalUsd.toStringAsFixed(2)}',
                    color: posColors.danger,
                  ),
                  _ExpenseSummaryCard(
                    label: 'Total Recorded',
                    value: '\$${state.allTimeTotalUsd.toStringAsFixed(2)}',
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('All (${state.expenses.length})'),
                      selected: state.selectedCategory == null,
                      onSelected: (_) => cubit.setCategoryFilter(null),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    ...ExpenseCategories.defaults.map((category) {
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(category),
                          selected: state.selectedCategory == category,
                          onSelected: (_) => cubit.setCategoryFilter(category),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: state.status == ExpensesStatus.loading
                    ? const Center(child: CircularProgressIndicator())
                    : expenses.isEmpty
                        ? Center(
                            child: Text(
                              'No expenses recorded yet.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.lg,
                            ),
                            itemCount: expenses.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.xs),
                            itemBuilder: (context, index) {
                              final expense = expenses[index];
                              return Card(
                                child: ListTile(
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: posColors.dangerContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusSm,
                                      ),
                                    ),
                                    child: Icon(
                                      expense.paymentMethod.icon,
                                      color: posColors.danger,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    expense.description,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${expense.category} • ${DateFormat.MMMd().add_jm().format(expense.createdAt.toLocal())}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '\$${expense.amountUsd.toStringAsFixed(2)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  color: posColors.danger,
                                                ),
                                          ),
                                          Text(
                                            'ZiG ${expense.amountZig.toStringAsFixed(0)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: posColors.zigColor,
                                                ),
                                          ),
                                        ],
                                      ),
                                      IconButton(
                                        tooltip: 'Delete expense',
                                        color: posColors.danger,
                                        onPressed: () =>
                                            _deleteExpense(context, expense),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _ExpenseSummaryCard extends StatelessWidget {
  const _ExpenseSummaryCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 2),
            Text(
              value,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
