import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/item_form_dialog.dart';

class MasterItemsCatalogView extends ConsumerStatefulWidget {
  const MasterItemsCatalogView({super.key});

  @override
  ConsumerState<MasterItemsCatalogView> createState() => _MasterItemsCatalogViewState();
}

class _MasterItemsCatalogViewState extends ConsumerState<MasterItemsCatalogView> {
  String _searchQuery = '';
  int? _selectedBrandId;
  int? _selectedCategoryId;
  int? _selectedSubCategoryId;

  Future<void> _deleteItem(InventoryItem it) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Master Item?'),
        content: Text('Are you sure you want to delete "${it.name}"? This will remove it from the master catalog.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if ((confirm ?? false) && mounted) {
      final currentUser = ref.read(authSessionNotifierProvider);
      final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
      final useCase = ref.read(deleteInventoryItemUseCaseProvider);
      final res = await useCase(userPermissions: userPermissions, id: it.id);
      if (!mounted) return;
      res.fold(
        onSuccess: (_) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(stockValuationProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Item "${it.name}" deleted successfully.')),
          );
        },
        onFailure: (f) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${f.message}'), backgroundColor: Colors.red),
          );
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(allInventoryItemsProvider);
    final brandsAsync = ref.watch(brandsProvider);
    final categoriesAsync = ref.watch(inventoryCategoriesProvider);
    final allSubCatsAsync = ref.watch(allSubCategoriesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Action & Title Header (Compact & Responsive)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                'Master Items Catalog',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.headingCol(context),
                ),
              ),
              PrimaryButton(
                label: 'Add New Item',
                icon: Icons.add,
                onPressed: () async {
                  final created = await showDialog<bool>(
                    context: context,
                    builder: (_) => const ItemFormDialog(),
                  );
                  if (created ?? false) {
                    ref.invalidate(allInventoryItemsProvider);
                    ref.invalidate(inventoryItemsProvider);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Filters Bar (Compact & Responsive)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 200,
                height: 32,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search item or code...',
                    prefixIcon: const Icon(Icons.search, size: 16),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.toLowerCase().trim()),
                ),
              ),
              brandsAsync.when(
                data: (brands) {
                  return SizedBox(
                    width: 140,
                    height: 32,
                    child: DropdownButtonFormField<int?>(
                      value: _selectedBrandId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All Brands', style: TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)),
                        ...brands.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (id) => setState(() => _selectedBrandId = id),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
              categoriesAsync.when(
                data: (categories) {
                  return SizedBox(
                    width: 140,
                    height: 32,
                    child: DropdownButtonFormField<int?>(
                      value: _selectedCategoryId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All Categories', style: TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)),
                        ...categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (id) => setState(() {
                        _selectedCategoryId = id;
                        _selectedSubCategoryId = null;
                      }),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
              allSubCatsAsync.when(
                data: (subs) {
                  final filteredSubs = _selectedCategoryId == null
                      ? subs
                      : subs.where((s) => s.categoryId == _selectedCategoryId).toList();
                  return SizedBox(
                    width: 140,
                    height: 32,
                    child: DropdownButtonFormField<int?>(
                      value: _selectedSubCategoryId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All Sub-Cats', style: TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis)),
                        ...filteredSubs.map((s) => DropdownMenuItem(value: s.id, child: Text(s.name, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis))),
                      ],
                      onChanged: (id) => setState(() => _selectedSubCategoryId = id),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
              if (_searchQuery.isNotEmpty || _selectedBrandId != null || _selectedCategoryId != null || _selectedSubCategoryId != null)
                TextButton.icon(
                  icon: const Icon(Icons.clear, size: 13),
                  label: const Text('Reset', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => setState(() {
                    _searchQuery = '';
                    _selectedBrandId = null;
                    _selectedCategoryId = null;
                    _selectedSubCategoryId = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Items Table
          Expanded(
            child: itemsAsync.when(
              data: (items) {
                final filtered = items.where((it) {
                  if (_selectedCategoryId != null && it.categoryId != _selectedCategoryId) return false;
                  if (_selectedSubCategoryId != null && it.subCategoryId != _selectedSubCategoryId) return false;
                  if (_selectedBrandId != null && it.brandId != _selectedBrandId) return false;
                  if (_searchQuery.isNotEmpty) {
                    final nameMatch = it.name.toLowerCase().contains(_searchQuery);
                    final codeMatch = it.itemCode != null && it.itemCode!.toLowerCase().contains(_searchQuery);
                    final brandMatch = it.brandName != null && it.brandName!.toLowerCase().contains(_searchQuery);
                    final catMatch = it.categoryName.toLowerCase().contains(_searchQuery);
                    if (!nameMatch && !codeMatch && !brandMatch && !catMatch) return false;
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      _searchQuery.isEmpty && _selectedBrandId == null && _selectedCategoryId == null
                          ? 'No items defined yet.\nClick "Add New Item" to register your first product.'
                          : 'No items match your search criteria.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  );
                }

                return Scrollbar(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: DataTable(
                        headingRowHeight: 34,
                        dataRowMinHeight: 40,
                        dataRowMaxHeight: 44,
                        columns: const [
                          DataColumn(label: Text('Item Code', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Name', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Brand', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Category & Sub-Cat', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Current In Stock', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Unit Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Selling Price', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Alert Limit', style: TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                        ],
                        rows: filtered.map((it) {
                          final isLow = it.isLowStock;
                          return DataRow(
                            cells: [
                              DataCell(
                                Text(
                                  it.itemCode ?? '-',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: it.itemCode != null ? AppColors.accent : AppColors.textMuted,
                                  ),
                                ),
                              ),
                              DataCell(Text(it.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text(it.brandName ?? '-')),
                              DataCell(
                                Text(
                                  it.subCategoryName != null && it.subCategoryName!.isNotEmpty
                                      ? '${it.categoryName} > ${it.subCategoryName}'
                                      : it.categoryName,
                                ),
                              ),
                              DataCell(
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isLow ? Colors.red.shade50 : Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isLow ? Colors.red.shade200 : Colors.green.shade200,
                                    ),
                                  ),
                                  child: Text(
                                    '${it.quantityOnHand} ${it.unit}${isLow ? " (Low Stock)" : ""}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isLow ? Colors.red.shade800 : Colors.green.shade800,
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(Text(it.unitCost.format())),
                              DataCell(Text(it.sellingPrice.format())),
                              DataCell(Text('${it.reorderLevel} ${it.unit}', style: const TextStyle(color: AppColors.textMuted))),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 18),
                                      tooltip: 'Edit Item',
                                      onPressed: () => showDialog<bool>(
                                        context: context,
                                        builder: (_) => ItemFormDialog(itemToEdit: it),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                      tooltip: 'Delete Item',
                                      onPressed: () => _deleteItem(it),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }
}
