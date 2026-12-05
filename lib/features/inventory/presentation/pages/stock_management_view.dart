import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/security/permission_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/item_form_dialog.dart';
import '../widgets/stock_movement_dialog.dart';
import '../widgets/stock_reconcile_dialog.dart';

class StockManagementView extends ConsumerStatefulWidget {
  const StockManagementView({super.key});

  @override
  ConsumerState<StockManagementView> createState() => _StockManagementViewState();
}

class _StockManagementViewState extends ConsumerState<StockManagementView> {
  int _viewIndex = 0; // 0 = Available Stock Balance Sheet, 1 = In & Out Movements Ledger
  String _itemSearch = '';
  String _movementSearch = '';
  bool _isListView = true; // Card View vs Table Sheet
  String _stockAvailabilityFilter = 'all'; // 'all', 'available', 'low', 'out'
  int? _selectedBrandId;
  int? _selectedCategoryId;
  int? _selectedSubCategoryId;

  Future<void> _onDeleteItem(BuildContext context, InventoryItem it) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Item?'),
        content: Text('Are you sure you want to delete "${it.name}"? This cannot be undone.'),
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
    if ((confirm ?? false) && context.mounted) {
      final currentUser = ref.read(authSessionNotifierProvider);
      final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
      final useCase = ref.read(deleteInventoryItemUseCaseProvider);
      final res = await useCase(userPermissions: userPermissions, id: it.id);
      if (!context.mounted) return;
      res.fold(
        onSuccess: (_) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(stockValuationProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Deleted "${it.name}" successfully.')),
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
    final valAsync = ref.watch(stockValuationProvider);
    final itemsAsync = ref.watch(allInventoryItemsProvider);
    final movementsAsync = ref.watch(inventoryMovementsProvider);
    final categoriesAsync = ref.watch(inventoryCategoriesProvider);
    final brandsAsync = ref.watch(brandsProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    final movements = movementsAsync.asData?.value ?? [];
    final itemInMap = <int, int>{};
    final itemOutMap = <int, int>{};
    int totalInUnits = 0;
    int totalOutUnits = 0;

    for (final m in movements) {
      if (m.movementType == 'in') {
        itemInMap[m.itemId] = (itemInMap[m.itemId] ?? 0) + m.quantity;
        totalInUnits += m.quantity;
      } else if (m.movementType == 'out') {
        itemOutMap[m.itemId] = (itemOutMap[m.itemId] ?? 0) + m.quantity;
        totalOutUnits += m.quantity;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top KPI Sleek Metric Strip (38px single-line bar)
        valAsync.when(
          data: (report) {
            final totalAvailableUnits = report.items.fold(0, (sum, it) => sum + it.quantityOnHand);

            return Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _inlineMetricChip(
                      icon: Icons.move_to_inbox_outlined,
                      label: 'Stock Aya (+In)',
                      value: '+$totalInUnits',
                      color: Colors.green.shade700,
                    ),
                    _vDivider(borderColor),
                    _inlineMetricChip(
                      icon: Icons.outbox_outlined,
                      label: 'Stock Gya (-Out)',
                      value: '-$totalOutUnits',
                      color: Colors.orange.shade700,
                    ),
                    _vDivider(borderColor),
                    _inlineMetricChip(
                      icon: Icons.inventory_2_outlined,
                      label: 'Baki Available',
                      value: '$totalAvailableUnits units',
                      color: AppColors.headingCol(context),
                    ),
                    _vDivider(borderColor),
                    _inlineMetricChip(
                      icon: Icons.savings_outlined,
                      label: 'Total Asset Value',
                      value: report.totalInventoryValue.format(),
                      color: AppColors.accent,
                    ),
                    _vDivider(borderColor),
                    _inlineMetricChip(
                      icon: Icons.warning_amber_outlined,
                      label: 'Low Stock Alerts',
                      value: '${report.lowStockCount}',
                      color: report.lowStockCount > 0 ? Colors.red.shade700 : Colors.green.shade700,
                    ),
                  ],
                ),
              ),
            );
          },
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const SizedBox.shrink(),
        ),
        const SizedBox(height: 6),

        // Sub-View Selector & Actions Bar (Compact & Responsive)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            SegmentedButton<int>(
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.inventory_2_outlined, size: 14),
                  label: Text('Stock Balance Sheet (Aya, Gya & Baki)', style: TextStyle(fontSize: 11.5)),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.history, size: 14),
                  label: Text('Stock In & Out Ledger (Audit Trail)', style: TextStyle(fontSize: 11.5)),
                ),
              ],
              selected: {_viewIndex},
              onSelectionChanged: (set) => setState(() => _viewIndex = set.first),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.swap_vert, size: 13),
                  label: const Text('Stock In / Out', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => const StockMovementDialog(),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.fact_check_outlined, size: 13),
                  label: const Text('Reconcile Count', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => const StockReconcileDialog(),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.refresh, size: 13),
                  label: const Text('Refresh', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    ref.invalidate(allInventoryItemsProvider);
                    ref.invalidate(inventoryItemsProvider);
                    ref.invalidate(stockValuationProvider);
                    ref.invalidate(inventoryMovementsProvider);
                  },
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Sub-View Content
        Expanded(
          child: _viewIndex == 0
              // VIEW A: Current Stock Levels (Catalog)
              ? Container(
                  decoration: BoxDecoration(
                    color: AppColors.cardBg(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: itemsAsync.when(
                    data: (items) {
                      final totalItems = items.length;
                      final availableCount = items.where((it) => it.quantityOnHand > 0).length;
                      final lowStockCount = items.where((it) => it.isLowStock && it.quantityOnHand > 0).length;
                      final outOfStockCount = items.where((it) => it.quantityOnHand <= 0).length;

                      final filtered = items.where((it) {
                        if (_selectedCategoryId != null && it.categoryId != _selectedCategoryId) return false;
                        if (_selectedSubCategoryId != null && it.subCategoryId != _selectedSubCategoryId) return false;
                        if (_selectedBrandId != null && it.brandId != _selectedBrandId) return false;
                        if (_itemSearch.isNotEmpty) {
                          final nameMatch = it.name.toLowerCase().contains(_itemSearch);
                          final codeMatch = it.itemCode != null && it.itemCode!.toLowerCase().contains(_itemSearch);
                          final brandMatch = it.brandName != null && it.brandName!.toLowerCase().contains(_itemSearch);
                          final catMatch = it.categoryName.toLowerCase().contains(_itemSearch);
                          if (!nameMatch && !codeMatch && !brandMatch && !catMatch) return false;
                        }
                        if (_stockAvailabilityFilter == 'available') {
                          if (it.quantityOnHand <= 0) return false;
                        } else if (_stockAvailabilityFilter == 'low') {
                          if (!it.isLowStock || it.quantityOnHand <= 0) return false;
                        } else if (_stockAvailabilityFilter == 'out') {
                          if (it.quantityOnHand > 0) return false;
                        }
                        return true;
                      }).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Unified Responsive Filter & Status Toolbar
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 190,
                                    height: 32,
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText: 'Search item or code...',
                                        prefixIcon: const Icon(Icons.search, size: 16),
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                      ),
                                      onChanged: (val) => setState(() => _itemSearch = val.toLowerCase().trim()),
                                    ),
                                  ),
                                  brandsAsync.when(
                                    data: (brands) {
                                      return SizedBox(
                                        width: 130,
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
                                        width: 130,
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
                                  if (_selectedBrandId != null || _selectedCategoryId != null || _selectedSubCategoryId != null || _itemSearch.isNotEmpty || _stockAvailabilityFilter != 'all')
                                    TextButton.icon(
                                      icon: const Icon(Icons.clear, size: 13),
                                      label: const Text('Reset', style: TextStyle(fontSize: 11)),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _itemSearch = '';
                                          _selectedBrandId = null;
                                          _selectedCategoryId = null;
                                          _selectedSubCategoryId = null;
                                          _stockAvailabilityFilter = 'all';
                                        });
                                      },
                                    ),
                                ],
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SegmentedButton<String>(
                                    style: SegmentedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                    ),
                                    segments: [
                                      ButtonSegment(value: 'all', label: Text('All ($totalItems)', style: const TextStyle(fontSize: 11))),
                                      ButtonSegment(
                                        value: 'available',
                                        icon: const Icon(Icons.check_circle_outline, size: 13, color: Colors.green),
                                        label: Text('Available ($availableCount)', style: TextStyle(fontSize: 11, color: availableCount > 0 ? Colors.green.shade800 : null)),
                                      ),
                                      ButtonSegment(
                                        value: 'low',
                                        icon: const Icon(Icons.warning_amber_rounded, size: 13, color: Colors.orange),
                                        label: Text('Low ($lowStockCount)', style: TextStyle(fontSize: 11, color: lowStockCount > 0 ? Colors.orange.shade900 : null)),
                                      ),
                                      ButtonSegment(
                                        value: 'out',
                                        icon: const Icon(Icons.cancel_outlined, size: 13, color: Colors.red),
                                        label: Text('Out ($outOfStockCount)', style: TextStyle(fontSize: 11, color: outOfStockCount > 0 ? Colors.red.shade800 : null)),
                                      ),
                                    ],
                                    selected: {_stockAvailabilityFilter},
                                    onSelectionChanged: (set) => setState(() => _stockAvailabilityFilter = set.first),
                                  ),
                                  SegmentedButton<bool>(
                                    style: SegmentedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                    ),
                                    segments: const [
                                      ButtonSegment(
                                        value: true,
                                        icon: Icon(Icons.view_agenda_outlined, size: 14),
                                        label: Text('List', style: TextStyle(fontSize: 11)),
                                      ),
                                      ButtonSegment(
                                        value: false,
                                        icon: Icon(Icons.table_chart_outlined, size: 14),
                                        label: Text('Table', style: TextStyle(fontSize: 11)),
                                      ),
                                    ],
                                    selected: {_isListView},
                                    onSelectionChanged: (set) => setState(() => _isListView = set.first),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Main Content (List View vs Table View)
                          Expanded(
                            child: filtered.isEmpty
                                ? Center(
                                    child: Text(
                                      _itemSearch.isEmpty && _selectedBrandId == null && _selectedCategoryId == null && _selectedSubCategoryId == null && _stockAvailabilityFilter == 'all'
                                          ? 'No inventory items registered.\nClick "Add Item Sheet" to add items.'
                                          : 'No items match your search & filter criteria.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: AppColors.textMuted),
                                    ),
                                  )
                                : (_isListView
                                    ? ListView.separated(
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                                        itemBuilder: (context, idx) {
                                          final it = filtered[idx];
                                          final isAvailable = it.quantityOnHand > 0;
                                          final isLow = it.isLowStock && isAvailable;
                                          final isOut = it.quantityOnHand <= 0;
                                          final totalValuation = it.unitCost * it.quantityOnHand;
                                          final totalIn = itemInMap[it.id] ?? 0;
                                          final totalOut = itemOutMap[it.id] ?? 0;

                                          return Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: isDark ? const Color(0xFF1E232A) : Colors.white,
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isOut
                                                    ? Colors.red.withValues(alpha: 0.35)
                                                    : (isLow
                                                        ? Colors.amber.withValues(alpha: 0.5)
                                                        : (isDark ? const Color(0xFF2E3846) : const Color(0xFFE2E8F0))),
                                                width: isLow || isOut ? 1.5 : 1.0,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                // Product Avatar
                                                Container(
                                                  width: 36,
                                                  height: 36,
                                                  decoration: BoxDecoration(
                                                    color: isOut
                                                        ? Colors.red.withValues(alpha: 0.1)
                                                        : (isLow
                                                            ? Colors.amber.withValues(alpha: 0.12)
                                                            : Colors.teal.withValues(alpha: 0.1)),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Icon(
                                                    isOut
                                                        ? Icons.remove_shopping_cart_outlined
                                                        : (isLow ? Icons.warning_amber_rounded : Icons.inventory_2_outlined),
                                                    color: isOut
                                                        ? Colors.red.shade700
                                                        : (isLow ? Colors.amber.shade800 : Colors.teal.shade700),
                                                    size: 19,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),

                                                // Item Description & Details
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Flexible(
                                                            child: Text(
                                                              it.name,
                                                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                          if (it.brandName != null && it.brandName!.isNotEmpty) ...[
                                                            const SizedBox(width: 6),
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                              decoration: BoxDecoration(
                                                                color: AppColors.accent.withValues(alpha: 0.12),
                                                                borderRadius: BorderRadius.circular(4),
                                                              ),
                                                              child: Text(
                                                                it.brandName!,
                                                                style: const TextStyle(
                                                                  fontSize: 10.5,
                                                                  fontWeight: FontWeight.w700,
                                                                  color: AppColors.accent,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Wrap(
                                                        spacing: 10,
                                                        runSpacing: 2,
                                                        crossAxisAlignment: WrapCrossAlignment.center,
                                                        children: [
                                                          if (it.itemCode != null && it.itemCode!.isNotEmpty)
                                                            Text(
                                                              'Code: ${it.itemCode}',
                                                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500),
                                                            ),
                                                          Text(
                                                            'Cat: ${it.categoryName}',
                                                            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                                          ),
                                                          Text(
                                                            'Aya: +$totalIn ${it.unit}',
                                                            style: TextStyle(fontSize: 11, color: Colors.green.shade800, fontWeight: FontWeight.bold),
                                                          ),
                                                          Text(
                                                            'Gya: -$totalOut ${it.unit}',
                                                            style: TextStyle(fontSize: 11, color: Colors.orange.shade800, fontWeight: FontWeight.bold),
                                                          ),
                                                          Text(
                                                            'Sale: ${it.sellingPrice.format()}',
                                                            style: TextStyle(
                                                              fontSize: 11.5,
                                                              fontWeight: FontWeight.w700,
                                                              color: Colors.teal.shade800,
                                                            ),
                                                          ),
                                                          Text(
                                                            'Val: ${totalValuation.format()}',
                                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 10),

                                                // Stock Availability Badge
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                                  decoration: BoxDecoration(
                                                    color: isOut
                                                        ? Colors.red.shade50
                                                        : (isLow ? Colors.amber.shade50 : Colors.green.shade50),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(
                                                      color: isOut
                                                          ? Colors.red.shade300
                                                          : (isLow ? Colors.amber.shade400 : Colors.green.shade400),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    isOut
                                                        ? 'OUT OF STOCK (0)'
                                                        : '${it.quantityOnHand} ${it.unit.toUpperCase()} AVAILABLE',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w900,
                                                      color: isOut
                                                          ? Colors.red.shade900
                                                          : (isLow ? Colors.amber.shade900 : Colors.green.shade900),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),

                                                // Actions
                                                IconButton(
                                                  icon: const Icon(Icons.edit_outlined, size: 17),
                                                  visualDensity: VisualDensity.compact,
                                                  tooltip: 'Edit Item',
                                                  onPressed: () => showDialog<bool>(
                                                    context: context,
                                                    builder: (_) => ItemFormDialog(itemToEdit: it),
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: const Icon(Icons.delete_outline, size: 17, color: Colors.red),
                                                  visualDensity: VisualDensity.compact,
                                                  tooltip: 'Delete Item',
                                                  onPressed: () => _onDeleteItem(context, it),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      )
                                    : Scrollbar(
                                              child: SingleChildScrollView(
                                                scrollDirection: Axis.horizontal,
                                                child: SingleChildScrollView(
                                                   child: DataTable(
                                                    headingRowHeight: 34,
                                                    dataRowMinHeight: 40,
                                                    dataRowMaxHeight: 44,
                                                    columns: const [
                                                      DataColumn(label: Text('Item Code', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Item Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Brand', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Category', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Stock Aya (+In)', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Stock Gya (-Out)', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Baki Available', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Unit Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Selling Price', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Total Value', style: TextStyle(fontWeight: FontWeight.bold))),
                                                      DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                                    ],
                                                    rows: filtered.map((it) {
                                                      final isLow = it.isLowStock;
                                                      final totalValuation = it.unitCost * it.quantityOnHand;
                                                      final totalIn = itemInMap[it.id] ?? 0;
                                                      final totalOut = itemOutMap[it.id] ?? 0;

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
                                                            Text(
                                                              '+$totalIn ${it.unit}',
                                                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade800),
                                                            ),
                                                          ),
                                                          DataCell(
                                                            Text(
                                                              '-$totalOut ${it.unit}',
                                                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange.shade800),
                                                            ),
                                                          ),
                                                          DataCell(
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                                              decoration: BoxDecoration(
                                                                color: it.quantityOnHand <= 0
                                                                    ? Colors.red.shade50
                                                                    : (isLow ? Colors.amber.shade50 : Colors.green.shade50),
                                                                borderRadius: BorderRadius.circular(6),
                                                                border: Border.all(
                                                                  color: it.quantityOnHand <= 0
                                                                      ? Colors.red.shade200
                                                                      : (isLow ? Colors.amber.shade300 : Colors.green.shade200),
                                                                ),
                                                              ),
                                                              child: Text(
                                                                '${it.quantityOnHand} ${it.unit}',
                                                                style: TextStyle(
                                                                  fontWeight: FontWeight.bold,
                                                                  color: it.quantityOnHand <= 0
                                                                      ? Colors.red.shade800
                                                                      : (isLow ? Colors.amber.shade900 : Colors.green.shade800),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                          DataCell(Text(it.unitCost.format())),
                                                          DataCell(Text(it.sellingPrice.format())),
                                                          DataCell(Text(totalValuation.format(), style: const TextStyle(fontWeight: FontWeight.bold))),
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
                                                                  onPressed: () => _onDeleteItem(context, it),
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
                                            )),
                                ),
                              ],
                            );
                          },
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (err, _) => Center(child: Text('Error: $err')),
                        ),
                      )
              // VIEW B: In & Out Movements Ledger (Audit Log)
              : Container(
                  decoration: BoxDecoration(
                    color: AppColors.cardBg(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // Search bar
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          SizedBox(
                            width: 300,
                            child: TextField(
                              decoration: InputDecoration(
                                hintText: 'Search movement log by item or reason...',
                                prefixIcon: const Icon(Icons.search, size: 18),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              onChanged: (val) => setState(() => _movementSearch = val.toLowerCase().trim()),
                            ),
                          ),
                          const Text(
                            'Append-only immutable stock transaction trail',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Movements Table
                      Expanded(
                        child: movementsAsync.when(
                          data: (movementsList) {
                            final filtered = movementsList.where((m) {
                              if (_movementSearch.isNotEmpty) {
                                final itemMatch = m.itemName.toLowerCase().contains(_movementSearch);
                                final reasonMatch = m.reason.toLowerCase().contains(_movementSearch);
                                if (!itemMatch && !reasonMatch) return false;
                              }
                              return true;
                            }).toList();

                            if (filtered.isEmpty) {
                              return Center(
                                child: Text(
                                  _movementSearch.isEmpty
                                      ? 'No stock movements recorded yet.'
                                      : 'No movements match your search.',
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
                                      DataColumn(label: Text('Date & Time', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Item Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Movement Type', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Quantity', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Unit Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Reason & Document Ref', style: TextStyle(fontWeight: FontWeight.bold))),
                                    ],
                                    rows: filtered.map((m) {
                                      final isIn = m.movementType == 'in';
                                      final isOut = m.movementType == 'out';

                                      return DataRow(
                                        cells: [
                                          DataCell(Text(DateFormat('dd/MM/yyyy HH:mm').format(m.movementDate))),
                                          DataCell(Text(m.itemName, style: const TextStyle(fontWeight: FontWeight.w600))),
                                          DataCell(
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isIn
                                                    ? Colors.green.shade50
                                                    : (isOut ? Colors.orange.shade50 : Colors.blue.shade50),
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: isIn
                                                      ? Colors.green.shade200
                                                      : (isOut ? Colors.orange.shade200 : Colors.blue.shade200),
                                                ),
                                              ),
                                              child: Text(
                                                isIn ? '🟢 Stock In (+)' : (isOut ? '🔴 Stock Out (-)' : '🔵 Adjustment'),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: isIn
                                                      ? Colors.green.shade800
                                                      : (isOut ? Colors.orange.shade800 : Colors.blue.shade800),
                                                ),
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              '${isIn ? "+" : (isOut ? "-" : "")}${m.quantity}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: isIn ? Colors.green.shade800 : (isOut ? Colors.orange.shade800 : null),
                                              ),
                                            ),
                                          ),
                                          DataCell(Text(m.unitCost.format())),
                                          DataCell(
                                            Text(
                                              m.reason,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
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
                ),
        ),
      ],
    );
  }

  Widget _inlineMetricChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500),
        ),
        Text(
          value,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  Widget _vDivider(Color borderColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Container(width: 1, height: 16, color: borderColor),
    );
  }
}
