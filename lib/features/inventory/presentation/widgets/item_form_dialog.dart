/// Add/Edit Inventory Item Modal Dialog (Strictly NO Barcodes).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';

class ItemFormDialog extends ConsumerStatefulWidget {
  const ItemFormDialog({super.key, this.itemToEdit});

  final InventoryItem? itemToEdit;

  @override
  ConsumerState<ItemFormDialog> createState() => _ItemFormDialogState();
}

class _ItemFormDialogState extends ConsumerState<ItemFormDialog> {
  final _itemCodeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _unitCtrl = TextEditingController(text: 'pcs');
  final _costCtrl = TextEditingController(text: '0');
  final _saleCtrl = TextEditingController(text: '0');
  final _reorderCtrl = TextEditingController(text: '5');
  int? _selectedCategoryId;
  int? _selectedSubCategoryId;
  int? _selectedBrandId;
  bool _isLoading = false;
  String? _errorMessage;

  bool get isEdit => widget.itemToEdit != null;

  @override
  void initState() {
    super.initState();
    if (widget.itemToEdit != null) {
      final it = widget.itemToEdit!;
      _itemCodeCtrl.text = it.itemCode ?? '';
      _nameCtrl.text = it.name;
      _unitCtrl.text = it.unit;
      _costCtrl.text = (it.unitCost.paisa % 100 == 0) ? (it.unitCost.paisa ~/ 100).toString() : (it.unitCost.paisa / 100.0).toString();
      _saleCtrl.text = (it.sellingPrice.paisa % 100 == 0) ? (it.sellingPrice.paisa ~/ 100).toString() : (it.sellingPrice.paisa / 100.0).toString();
      _reorderCtrl.text = it.reorderLevel.toString();
      _selectedCategoryId = it.categoryId;
      _selectedSubCategoryId = it.subCategoryId;
      _selectedBrandId = it.brandId;
    }
  }

  @override
  void dispose() {
    _itemCodeCtrl.dispose();
    _nameCtrl.dispose();
    _unitCtrl.dispose();
    _costCtrl.dispose();
    _saleCtrl.dispose();
    _reorderCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'Item name is required.');
      return;
    }

    if (_selectedCategoryId == null) {
      setState(() => _errorMessage = 'Please select a Category.');
      return;
    }

    final initialQty = isEdit ? widget.itemToEdit!.quantityOnHand : 0;
    final costRupees = double.tryParse(_costCtrl.text.trim()) ?? 0;
    final saleRupees = double.tryParse(_saleCtrl.text.trim()) ?? 0;
    final reorderLevel = int.tryParse(_reorderCtrl.text.trim()) ?? 5;
    final itemCode = _itemCodeCtrl.text.trim().isEmpty ? null : _itemCodeCtrl.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final categoriesAsync = ref.read(inventoryCategoriesProvider);
    final effectiveCategoryId = _selectedCategoryId ?? categoriesAsync.asData?.value.firstOrNull?.id;
    if (effectiveCategoryId == null) {
      setState(() => _errorMessage = 'Please select a Category.');
      return;
    }

    if (isEdit) {
      final updateUseCase = ref.read(updateInventoryItemUseCaseProvider);
      final res = await updateUseCase(
        userPermissions: userPermissions,
        id: widget.itemToEdit!.id,
        categoryId: effectiveCategoryId,
        subCategoryId: _selectedSubCategoryId,
        brandId: _selectedBrandId,
        itemCode: itemCode,
        name: name,
        unit: _unitCtrl.text.trim().isEmpty ? 'pcs' : _unitCtrl.text.trim(),
        unitCost: Money.fromRupees(costRupees),
        sellingPrice: Money.fromRupees(saleRupees),
        reorderLevel: reorderLevel,
      );

      if (!mounted) return;
      res.fold(
        onSuccess: (_) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(stockValuationProvider);
          ref.invalidate(lowStockAlertsProvider);
          Navigator.of(context).pop(true);
        },
        onFailure: (f) => setState(() {
          _isLoading = false;
          _errorMessage = f.message;
        }),
      );
    } else {
      final createUseCase = ref.read(createInventoryItemUseCaseProvider);
      final res = await createUseCase(
        userPermissions: userPermissions,
        categoryId: effectiveCategoryId,
        subCategoryId: _selectedSubCategoryId,
        brandId: _selectedBrandId,
        itemCode: itemCode,
        name: name,
        unit: _unitCtrl.text.trim().isEmpty ? 'pcs' : _unitCtrl.text.trim(),
        initialQuantity: initialQty,
        unitCost: Money.fromRupees(costRupees),
        sellingPrice: Money.fromRupees(saleRupees),
        reorderLevel: reorderLevel,
        createdBy: createdBy,
      );

      if (!mounted) return;
      res.fold(
        onSuccess: (_) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(stockValuationProvider);
          ref.invalidate(lowStockAlertsProvider);
          Navigator.of(context).pop(true);
        },
        onFailure: (f) => setState(() {
          _isLoading = false;
          _errorMessage = f.message;
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(inventoryCategoriesProvider);
    final brandsAsync = ref.watch(brandsProvider);
    final allSubCatsAsync = ref.watch(allSubCategoriesProvider);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEdit ? 'Edit Inventory Item' : 'Add Inventory Item',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.headingCol(context),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (_errorMessage != null) ...[
                  ErrorBanner(message: _errorMessage!),
                  const SizedBox(height: 12),
                ],

                // Row 1: Brand & Item Code
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: brandsAsync.when(
                        data: (brands) {
                          final validBrandId = brands.any((b) => b.id == _selectedBrandId) ? _selectedBrandId : null;
                          return DropdownButtonFormField<int?>(
                            value: validBrandId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Brand / Manufacturer',
                              hintText: 'e.g. Oxford, Dollar, Piano',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('-- None / Unbranded --'),
                              ),
                              ...brands.map((b) => DropdownMenuItem<int?>(
                                    value: b.id,
                                    child: Text(b.name, overflow: TextOverflow.ellipsis),
                                  )),
                            ],
                            onChanged: (id) => setState(() => _selectedBrandId = id),
                          );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (err, _) => Text('Brands error: $err'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 2,
                      child: AppTextField(
                        controller: _itemCodeCtrl,
                        label: 'Item Code / SKU',
                        hint: 'e.g. ITM-001',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Row 2: Category & Sub-Category
                Row(
                  children: [
                    Expanded(
                      child: categoriesAsync.when(
                        data: (categories) {
                          final validCatId = categories.any((c) => c.id == _selectedCategoryId)
                              ? _selectedCategoryId
                              : (categories.isNotEmpty ? categories.first.id : null);
                          return DropdownButtonFormField<int?>(
                            value: validCatId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Category *',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                            items: categories
                                .map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (id) => setState(() {
                              _selectedCategoryId = id;
                              _selectedSubCategoryId = null; // reset subcategory on category change
                            }),
                          );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (err, _) => Text('Categories error: $err'),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: allSubCatsAsync.when(
                        data: (allSubs) {
                          final currentCat = _selectedCategoryId ?? (categoriesAsync.asData?.value.firstOrNull?.id);
                          final filteredSubs = currentCat == null
                              ? allSubs
                              : allSubs.where((s) => s.categoryId == currentCat).toList();
                          final validSubId = filteredSubs.any((s) => s.id == _selectedSubCategoryId) ? _selectedSubCategoryId : null;
                          return DropdownButtonFormField<int?>(
                            value: validSubId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Sub-Category',
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('-- None / General --'),
                              ),
                              ...filteredSubs.map((s) => DropdownMenuItem<int?>(
                                    value: s.id,
                                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                                  )),
                            ],
                            onChanged: (id) => setState(() => _selectedSubCategoryId = id),
                          );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (err, _) => Text('Sub-categories error: $err'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Row 3: Item Name
                AppTextField(
                  controller: _nameCtrl,
                  label: 'Item Name *',
                  hint: 'e.g. Mathematics Textbook 9th, Pointer Pen 0.8mm',
                ),
                const SizedBox(height: 14),

                // Row 4: Unit of Measure & Reorder Alert Level
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _unitCtrl,
                        label: 'Unit of Measure *',
                        hint: 'pcs, box, pack, set, ream',
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AppTextField(
                        controller: _reorderCtrl,
                        label: 'Low-Stock Alert Level',
                        hint: 'Alert when stock is below',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Row 5: Purchase Cost & Selling Price
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _costCtrl,
                        label: 'Purchase Cost (PKR) *',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AppTextField(
                        controller: _saleCtrl,
                        label: 'Selling / POS Price (PKR)',
                        hint: 'Charge price to customer/student',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (isEdit)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.inventory_2_outlined, size: 16, color: AppColors.accent),
                        const SizedBox(width: 8),
                        Text(
                          'Current Stock on Hand: ${widget.itemToEdit!.quantityOnHand} ${widget.itemToEdit!.unit} (Managed automatically via purchases & sales)',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: Colors.blue),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Item will be created with 0 initial stock. Stock will be added automatically when you record a Purchase from a Supplier.',
                            style: TextStyle(fontSize: 11.5, color: Colors.blueGrey),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    PrimaryButton(
                      label: isEdit ? 'Update Item' : 'Save Item',
                      icon: Icons.check,
                      isLoading: _isLoading,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
