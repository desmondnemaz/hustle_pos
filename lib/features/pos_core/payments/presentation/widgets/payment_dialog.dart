import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';

class PaymentResult {
  const PaymentResult({
    required this.currency,
    required this.paymentMethod,
    required this.amountTendered,
    this.customerLeftChange = false,
    this.customerContact,
  });

  final CurrencyCode currency;
  final PaymentMethod paymentMethod;
  final double amountTendered;
  final bool customerLeftChange;
  final String? customerContact;
}

/// Dual-currency payment modal supporting Cash, Mobile Money, and Bank.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.totalUsd,
    required this.zigRatePerUsd,
    required this.initialCurrency,
  });

  final double totalUsd;
  final double zigRatePerUsd;
  final CurrencyCode initialCurrency;

  static Future<PaymentResult?> show(
    BuildContext context, {
    required double totalUsd,
    required double zigRatePerUsd,
    required CurrencyCode initialCurrency,
  }) {
    return showDialog<PaymentResult>(
      context: context,
      builder: (_) => PaymentDialog(
        totalUsd: totalUsd,
        zigRatePerUsd: zigRatePerUsd,
        initialCurrency: initialCurrency,
      ),
    );
  }

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  late CurrencyCode _currency;
  PaymentMethod _method = PaymentMethod.cash;
  late final TextEditingController _tenderedController;
  final TextEditingController _customerContactController =
      TextEditingController();
  bool _customerLeftChange = false;
  String? _error;

  double get _dueAmount => _currency == CurrencyCode.usd
      ? widget.totalUsd
      : widget.totalUsd * widget.zigRatePerUsd;

  @override
  void initState() {
    super.initState();
    _currency = widget.initialCurrency;
    _tenderedController = TextEditingController(
      text: _formatAmount(_dueAmount),
    );
  }

  @override
  void dispose() {
    _tenderedController.dispose();
    _customerContactController.dispose();
    super.dispose();
  }

  String _formatAmount(double amount) {
    return _currency == CurrencyCode.usd
        ? amount.toStringAsFixed(2)
        : amount.toStringAsFixed(0);
  }

  void _switchCurrency(CurrencyCode next) {
    setState(() {
      _currency = next;
      _error = null;
      _tenderedController.text = _formatAmount(_dueAmount);
    });
  }

  void _submit() {
    final tendered = double.tryParse(_tenderedController.text.trim()) ?? 0;
    if (tendered + 0.001 < _dueAmount) {
      setState(() {
        _error =
            'Amount tendered must be at least ${_currency.symbol} ${_formatAmount(_dueAmount)}.';
      });
      return;
    }

    final change = (tendered - _dueAmount).clamp(0.0, double.infinity);
    final contact = _customerContactController.text.trim();
    if (_customerLeftChange && change > 0.005 && contact.isEmpty) {
      setState(() {
        _error = 'Enter customer name or phone for the change left.';
      });
      return;
    }

    Navigator.of(context).pop(
      PaymentResult(
        currency: _currency,
        paymentMethod: _method,
        amountTendered: tendered,
        customerLeftChange: _customerLeftChange && change > 0.005,
        customerContact:
            (_customerLeftChange && change > 0.005) ? contact : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posColors = context.posColors;
    final tendered = double.tryParse(_tenderedController.text.trim()) ?? 0;
    final change = (tendered - _dueAmount).clamp(0.0, double.infinity);

    return AlertDialog(
      title: Text(
        'Take Payment',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: AppSpacing.cardPadding,
                decoration: BoxDecoration(
                  color: _currency == CurrencyCode.usd
                      ? posColors.usdContainer
                      : posColors.zigContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Column(
                  children: [
                    Text(
                      'Total Due',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      '${_currency.symbol} ${_formatAmount(_dueAmount)}',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: _currency == CurrencyCode.usd
                                ? posColors.usdColor
                                : posColors.zigColor,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
                onSelectionChanged: (s) => _switchCurrency(s.first),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Payment Method',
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
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Amount Tendered',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _tenderedController.text = _formatAmount(_dueAmount);
                        _error = null;
                      });
                    },
                    child: const Text('Exact'),
                  ),
                ],
              ),
              TextField(
                controller: _tenderedController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixText: '${_currency.symbol} ',
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: posColors.danger),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Change Due', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    '${_currency.symbol} ${_formatAmount(change)}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: posColors.success,
                        ),
                  ),
                ],
              ),
              if (change > 0.005) ...[
                const SizedBox(height: AppSpacing.xs),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _customerLeftChange,
                  onChanged: (v) {
                    setState(() {
                      _customerLeftChange = v ?? false;
                      _error = null;
                    });
                  },
                  title: const Text('Customer left change'),
                ),
                if (_customerLeftChange) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  TextField(
                    controller: _customerContactController,
                    decoration: const InputDecoration(
                      labelText: 'Customer Name / Phone',
                      hintText: 'e.g. Tinashe • 0772 123 456',
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ],
              ],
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
          child: const Text('Complete Sale'),
        ),
      ],
    );
  }
}
