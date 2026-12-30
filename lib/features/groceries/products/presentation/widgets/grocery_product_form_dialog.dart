import 'package:flutter/material.dart';
import 'package:hustle_pos/core/theme/app_spacing.dart';
import 'package:hustle_pos/core/theme/app_theme.dart';
import 'package:hustle_pos/core/theme/pos_theme_extension.dart';
import 'package:hustle_pos/core/widgets/pos_feedback.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class GroceryProductFormResult {
  const GroceryProductFormResult({
    this.product,
    this.deleted = false,
  });

  final GroceryProduct? product;
  final bool deleted;
}

/// Modal dialog to create, edit, or delete a [GroceryProduct].
class GroceryProductFormDialog extends StatefulWidget {
  const GroceryProductFormDialog({
    super.key,
    this.existingProduct,
    this.availableCategories = GroceryCategories.defaults,
  });

  final GroceryProduct? existingProduct;
  final List<String> availableCategories;

  static Future<GroceryProductFormResult?> show(
    BuildContext context, {
    GroceryProduct? existingProduct,
    List<String> availableCategories = GroceryCategories.defaults,
  }) {
    return showDialog<GroceryProductFormResult>(
      context: context,
      builder: (_) => GroceryProductFormDialog(
        existingProduct: existingProduct,
        availableCategories: availableCategories,
      ),
    );
  }

  @override
  State<GroceryProductFormDialog> createState() =>
      _GroceryProductFormDialogState();
}

class _GroceryProductFormDialogState extends State<GroceryProductFormDialog> {
  static const Uuid _uuid = Uuid();
  static const String _customCategoryKey = '__custom__';

  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _stockController;
  late final TextEditingController _reorderController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _customCategoryController;

  late List<String> _categoryOptions;
  late String _selectedCategoryOption;
  late bool _isFavorite;
  DateTime? _expiryDate;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.existingProduct;
    _nameController = TextEditingController(text: p?.name ?? '');
    _priceController = TextEditingController(
      text: p != null ? p.priceUsd.toStringAsFixed(2) : '',
    );
    _costController = TextEditingController(
      text: p != null ? p.costUsd.toStringAsFixed(2) : '',
    );
    _stockController = TextEditingController(
      text: p != null ? p.stockQty.toStringAsFixed(0) : '0',
    );
    _reorderController = TextEditingController(
      text: p != null ? p.lowStockThreshold.toStringAsFixed(0) : '5',
    );
    _skuController = TextEditingController(text: p?.sku ?? '');
    _barcodeController = TextEditingController(text: p?.barcode ?? '');
    _customCategoryController = TextEditingController();

    _categoryOptions = List<String>.from(widget.availableCategories);
    if (p != null && !_categoryOptions.contains(p.category)) {
      _categoryOptions.add(p.category);
    }
    _selectedCategoryOption = p?.category ?? _categoryOptions.first;
    _isFavorite = p?.isFavorite ?? false;
    _expiryDate = p?.expiryDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _costController.dispose();
    _stockController.dispose();
    _reorderController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate ?? now.add(const Duration(days: 30)),
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null) {
      setState(() => _expiryDate = picked);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existingProduct;
    if (existing == null) return;
    final confirmed = await PosFeedback.confirm(
      context,
      title: 'Delete Product',
      message: 'Remove "${existing.name}" from your grocery inventory?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (confirmed && mounted) {
      Navigator.of(context).pop(const GroceryProductFormResult(deleted: true));
    }
  }

  void _submit() {
    final name = _nameController.text.trim();
    final price = double.tryParse(_priceController.text.trim());
    final cost = double.tryParse(_costController.text.trim()) ?? 0;
    final stock = double.tryParse(_stockController.text.trim()) ?? 0;
    final reorderLevel = double.tryParse(_reorderController.text.trim()) ?? 5;
    final category = _selectedCategoryOption == _customCategoryKey
        ? _customCategoryController.text.trim()
        : _selectedCategoryOption;

    if (name.isEmpty) {
      setState(() => _error = 'Product name is required.');
      return;
    }
    if (category.isEmpty) {
      setState(() => _error = 'Enter a custom category name.');
      return;
    }
    if (price == null || price <= 0) {
      setState(() => _error = 'Enter a valid USD selling price.');
      return;
    }

    final existing = widget.existingProduct;
    final product = GroceryProduct(
      id: existing?.id ?? _uuid.v4(),
      name: name,
      category: category,
      priceUsd: price,
      costUsd: cost < 0 ? 0 : cost,
      stockQty: stock < 0 ? 0 : stock,
      lowStockThreshold: reorderLevel < 0 ? 0 : reorderLevel,
      sku: _skuController.text.trim().isEmpty
          ? null
          : _skuController.text.trim(),
      barcode: _barcodeController.text.trim().isEmpty
          ? null
          : _barcodeController.text.trim(),
      isFavorite: _isFavorite,
      expiryDate: _expiryDate,
      updatedAt: DateTime.now(),
    );

    Navigator.of(context).pop(GroceryProductFormResult(product: product));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingProduct != null;
    final posColors = context.posColors;
    final dateLabel = _expiryDate != null
        ? DateFormat.yMMMd().format(_expiryDate!)
        : 'No expiry date';

    final price = double.tryParse(_priceController.text.trim()) ?? 0;
    final cost = double.tryParse(_costController.text.trim()) ?? 0;
    final marginUsd = price - cost;
    final marginPct = price > 0 ? (marginUsd / price) * 100 : 0.0;

    return AlertDialog(
      title: Text(isEditing ? 'Edit Grocery Item' : 'Add Grocery Item'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                PosErrorBanner(message: _error!),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text('Product Name', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  hintText: 'e.g. Mazoe Orange Crush 2L',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('Category', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xxs),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategoryOption,
                items: [
                  ..._categoryOptions
                      .map((c) => DropdownMenuItem(value: c, child: Text(c))),
                  const DropdownMenuItem(
                    value: _customCategoryKey,
                    child: Text('+ Custom Category...'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedCategoryOption = value);
                  }
                },
              ),
              if (_selectedCategoryOption == _customCategoryKey) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Custom Category Name',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xxs),
                TextField(
                  controller: _customCategoryController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Airtime & Bundles',
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Price (USD)',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        TextField(
                          controller: _priceController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            prefixText: '\$ ',
                            hintText: '0.00',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cost (USD)',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        TextField(
                          controller: _costController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            prefixText: '\$ ',
                            hintText: '0.00',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (price > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: marginUsd >= 0
                        ? posColors.successContainer
                        : posColors.dangerContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Text(
                    'Profit Margin: \$${marginUsd.toStringAsFixed(2)} (${marginPct.toStringAsFixed(0)}%)',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: marginUsd >= 0
                              ? posColors.success
                              : posColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stock Qty',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        TextField(
                          controller: _stockController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: '0'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reorder Level',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        TextField(
                          controller: _reorderController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(hintText: '5'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'SKU / Code',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: _skuController,
                decoration: const InputDecoration(
                  hintText: 'Optional',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Barcode (Optional)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              TextField(
                controller: _barcodeController,
                decoration: const InputDecoration(
                  hintText: 'Ready for future scanner',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickExpiryDate,
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(dateLabel, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (_expiryDate != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      tooltip: 'Clear expiry date',
                      onPressed: () => setState(() => _expiryDate = null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _isFavorite,
                onChanged: (v) => setState(() => _isFavorite = v ?? false),
                title: const Text('Pin to Quick Checkout Favorites'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (isEditing)
          OutlinedButton.icon(
            style: AppTheme.cancelButtonStyle(context),
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete'),
          ),
        OutlinedButton(
          style: AppTheme.cancelButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEditing ? 'Save Changes' : 'Add Item'),
        ),
      ],
    );
  }
}
