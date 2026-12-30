import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

class NewExpenseInput {
  const NewExpenseInput({
    required this.category,
    required this.description,
    required this.currency,
    required this.amount,
    required this.paymentMethod,
  });

  final String category;
  final String description;
  final CurrencyCode currency;
  final double amount;
  final PaymentMethod paymentMethod;
}

/// Modal dialog for recording a shop expense in USD or ZiG.
class AddExpenseDialog extends StatefulWidget {
  const AddExpenseDialog({
    super.key,
    required this.initialCurrency,
  });

  final CurrencyCode initialCurrency;

  static Future<NewExpenseInput?> show(
    BuildContext context, {
    required CurrencyCode initialCurrency,
  }) {
    return showDialog<NewExpenseInput>(
      context: context,
      builder: (_) => AddExpenseDialog(initialCurrency: initialCurrency),
    );
  }

  @override
  State<AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<AddExpenseDialog> {
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  String _category = ExpenseCategories.defaults.first;
  late CurrencyCode _currency;
  PaymentMethod _method = PaymentMethod.cash;
  String? _error;

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
  }

  @override
  void dispose() {
    _descController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    final desc = _descController.text.trim();
    final amount = double.tryParse(_amountController.text.trim());

    if (desc.isEmpty) {
      setState(() => _error = 'Enter a short description.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter a valid expense amount.');
      return;
    }

    Navigator.of(context).pop(
      NewExpenseInput(
        category: _category,
        description: desc,
        currency: _currency,
        amount: amount,
        paymentMethod: _method,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Record Expense',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text('Category', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xxs),
              DropdownButtonFormField<String>(
                initialValue: _category,
                items: ExpenseCategories.defaults
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Description',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: _descController,
                decoration: const InputDecoration(
                  hintText: 'e.g. ZESA tokens, delivery kombi',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Currency', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              SegmentedButton<CurrencyCode>(
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  selectedForegroundColor:
                      Theme.of(context).colorScheme.onPrimaryContainer,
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
                selected: {_currency},
                onSelectionChanged: (s) =>
                    setState(() => _currency = s.first),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Amount', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixText: '${_currency.symbol} ',
                  hintText: '0.00',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Paid With',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: PaymentMethod.values.map((m) {
                  return ChoiceChip(
                    avatar: Icon(m.icon, size: 16),
                    label: Text(m.label),
                    selected: _method == m,
                    onSelected: (_) => setState(() => _method = m),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save Expense'),
        ),
      ],
    );
  }
}
