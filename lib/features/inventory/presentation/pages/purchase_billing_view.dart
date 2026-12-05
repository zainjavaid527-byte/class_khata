import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/purchase_receipt_dialog.dart';
import '../widgets/supplier_dialog.dart';
import 'purchase_order_screen.dart';

class PurchaseBillingView extends ConsumerStatefulWidget {
  const PurchaseBillingView({super.key});

  @override
  ConsumerState<PurchaseBillingView> createState() => _PurchaseBillingViewState();
}

class _PurchaseBillingViewState extends ConsumerState<PurchaseBillingView> {
  int _viewMode = 0; // 0 = Purchase Invoices & Bills, 1 = Item-wise Purchased Record ("Kya Kya Purchase Kiya")
  String _purchaseSearch = '';
  String _itemSearch = '';
  String _statusFilter = 'all'; // 'all', 'unpaid', 'paid'

  @override
  Widget build(BuildContext context) {
    final purchasesAsync = ref.watch(purchasesProvider);
    final movementsAsync = ref.watch(inventoryMovementsProvider);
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
          // Header & Top Actions Bar (Compact & Responsive)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                'Purchase Sheet (Supplier Invoices & Consignments)',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.headingCol(context),
                ),
              ),
              Wrap(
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
                        icon: Icon(Icons.receipt_long_outlined, size: 14),
                        label: Text('Purchase Bills', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.inventory_2_outlined, size: 14),
                        label: Text('Purchased Items Record', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: {_viewMode},
                    onSelectionChanged: (set) => setState(() => _viewMode = set.first),
                  ),
                  PrimaryButton(
                    label: 'New Purchase Bill',
                    icon: Icons.add_shopping_cart,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PurchaseOrderScreen()),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Main View Content
          Expanded(
            child: _viewMode == 0
                ? _buildPurchaseBillsView(context, purchasesAsync, borderColor)
                : _buildPurchasedItemsRecordView(context, movementsAsync, borderColor),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Purchase Bills & Invoices Sheet
  // ---------------------------------------------------------------------------

  Widget _buildPurchaseBillsView(
    BuildContext context,
    AsyncValue<List<PurchaseRecord>> purchasesAsync,
    Color borderColor,
  ) {
    return purchasesAsync.when(
      data: (purchases) {
        final totalBills = purchases.length;
        final totalBillPaisa = purchases.fold<int>(0, (acc, p) => acc + p.totalAmount.paisa);
        final totalPaidPaisa = purchases.fold<int>(0, (acc, p) => acc + p.paidAmount.paisa);
        final totalUdharPaisa = purchases.fold<int>(0, (acc, p) => acc + p.balanceDue.paisa);
        final unpaidCount = purchases.where((p) => p.balanceDue.paisa > 0).length;

        final filtered = purchases.where((p) {
          final isUnpaid = p.balanceDue.paisa > 0;
          if (_statusFilter == 'unpaid' && !isUnpaid) return false;
          if (_statusFilter == 'paid' && isUnpaid) return false;

          if (_purchaseSearch.isNotEmpty) {
            final pNumMatch = p.purchaseNumber.toLowerCase().contains(_purchaseSearch);
            final sNameMatch = p.supplierName.toLowerCase().contains(_purchaseSearch);
            final invMatch = p.invoiceNumber != null && p.invoiceNumber!.toLowerCase().contains(_purchaseSearch);
            if (!pNumMatch && !sNameMatch && !invMatch) return false;
          }
          return true;
        }).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Sleek Metric Strip (36px single-line bar)
            Container(
              height: 36,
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
                    _metricChip(
                      icon: Icons.local_shipping_outlined,
                      label: 'Total Purchases',
                      value: Money.fromPaisa(totalBillPaisa).format(),
                      color: AppColors.accent,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.account_balance_wallet_outlined,
                      label: 'Paid to Suppliers',
                      value: Money.fromPaisa(totalPaidPaisa).format(),
                      color: Colors.green.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.warning_amber_rounded,
                      label: 'Supplier Udhaar (Pending)',
                      value: Money.fromPaisa(totalUdharPaisa).format(),
                      color: unpaidCount > 0 ? Colors.orange.shade800 : Colors.teal.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.receipt_long_outlined,
                      label: 'Bills Count',
                      value: '$totalBills bills',
                      color: AppColors.headingCol(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),

            // Search & Filter Toolbar (Compact & Responsive)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260, minWidth: 160),
                  child: SizedBox(
                    height: 32,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search purchase #, supplier or inv...',
                        prefixIcon: const Icon(Icons.search, size: 16),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      onChanged: (val) => setState(() => _purchaseSearch = val.toLowerCase().trim()),
                    ),
                  ),
                ),
                SegmentedButton<String>(
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  segments: [
                    ButtonSegment(value: 'all', label: Text('All Bills ($totalBills)', style: const TextStyle(fontSize: 11))),
                    ButtonSegment(
                      value: 'unpaid',
                      icon: const Icon(Icons.warning_amber_rounded, size: 13, color: Colors.orange),
                      label: Text(
                        unpaidCount > 0 ? 'Udhaar ($unpaidCount)' : 'Udhaar (0)',
                        style: TextStyle(
                          fontSize: 11,
                          color: unpaidCount > 0 ? Colors.orange.shade900 : null,
                          fontWeight: unpaidCount > 0 ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                    const ButtonSegment(value: 'paid', label: Text('Fully Paid', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {_statusFilter},
                  onSelectionChanged: (set) => setState(() => _statusFilter = set.first),
                ),
                if (_purchaseSearch.isNotEmpty || _statusFilter != 'all')
                  TextButton.icon(
                    icon: const Icon(Icons.clear, size: 13),
                    label: const Text('Reset', style: TextStyle(fontSize: 11)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() {
                      _purchaseSearch = '';
                      _statusFilter = 'all';
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 6),

            // DataTable of Purchase Bills
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _purchaseSearch.isEmpty && _statusFilter == 'all'
                            ? 'No purchases recorded yet.\nClick "New Purchase Bill" to record stock purchases.'
                            : 'No matching purchase bills found.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          child: Scrollbar(
                            thumbVisibility: true,
                            notificationPredicate: (notif) => notif.depth == 1,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                                child: DataTable(
                                  headingRowHeight: 34,
                                  dataRowMinHeight: 40,
                                  dataRowMaxHeight: 44,
                                  columns: const [
                                    DataColumn(label: Text('Purchase #', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Date', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Supplier Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Supplier Invoice #', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Total Bill', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Paid Amount', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Balance (Udhaar)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                  rows: filtered.map((p) {
                                    final isFullPaid = p.balanceDue.isZero;

                                    return DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            p.purchaseNumber,
                                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
                                          ),
                                        ),
                                        DataCell(Text(DateFormat('dd/MM/yyyy').format(p.purchaseDate))),
                                        DataCell(Text(p.supplierName, style: const TextStyle(fontWeight: FontWeight.w600))),
                                        DataCell(Text(p.invoiceNumber ?? '-')),
                                        DataCell(
                                          Text(
                                            p.totalAmount.format(),
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.paidAmount.format()),
                                              Text(
                                                p.paymentMode.toUpperCase(),
                                                style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            isFullPaid ? 'Cleared (0)' : p.balanceDue.format(),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: isFullPaid ? Colors.green.shade800 : Colors.red.shade800,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            type: isFullPaid ? StatusBadgeType.paid : StatusBadgeType.overdue,
                                            label: isFullPaid ? 'Paid' : 'Unpaid: ${p.balanceDue.format()}',
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.receipt_long, color: AppColors.accent, size: 20),
                                                tooltip: 'View Purchased Items & Receipt',
                                                onPressed: () => showDialog<void>(
                                                  context: context,
                                                  builder: (_) => PurchaseReceiptDialog(purchase: p),
                                                ),
                                              ),
                                              if (!isFullPaid) ...[
                                                const SizedBox(width: 4),
                                                ElevatedButton.icon(
                                                  icon: const Icon(Icons.payment, size: 13),
                                                  label: const Text('Pay Udhaar', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.red.shade700,
                                                    foregroundColor: Colors.white,
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                  ),
                                                  onPressed: () async {
                                                    final paid = await showDialog<bool>(
                                                      context: context,
                                                      builder: (_) => SupplierPaymentDialog(preselectedSupplierId: p.supplierId),
                                                    );
                                                    if (paid ?? false) {
                                                      ref.invalidate(purchasesProvider);
                                                      ref.invalidate(suppliersProvider);
                                                      ref.invalidate(supplierLedgerProvider(p.supplierId));
                                                    }
                                                  },
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Purchased Items Record Sheet ("Kya Kya Purchase Kiya")
  // ---------------------------------------------------------------------------

  Widget _buildPurchasedItemsRecordView(
    BuildContext context,
    AsyncValue<List<InventoryMovement>> movementsAsync,
    Color borderColor,
  ) {
    return movementsAsync.when(
      data: (movements) {
        // Filter only Stock In movements which come from Purchases
        final purchasedItems = movements.where((m) => m.movementType == 'in').toList();
        final totalUnitsPurchased = purchasedItems.fold<int>(0, (acc, m) => acc + m.quantity);

        final filtered = purchasedItems.where((m) {
          if (_itemSearch.isNotEmpty) {
            final nameMatch = m.itemName.toLowerCase().contains(_itemSearch);
            final reasonMatch = m.reason.toLowerCase().contains(_itemSearch);
            final refMatch = m.referenceNumber != null && m.referenceNumber!.toLowerCase().contains(_itemSearch);
            if (!nameMatch && !reasonMatch && !refMatch) return false;
          }
          return true;
        }).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Sleek Metric Strip (36px single-line bar)
            Container(
              height: 36,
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
                    _metricChip(
                      icon: Icons.move_to_inbox_outlined,
                      label: 'Total Stock In (Purchased)',
                      value: '+$totalUnitsPurchased units',
                      color: Colors.green.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.format_list_bulleted,
                      label: 'Purchased Line Records',
                      value: '${purchasedItems.length} transactions',
                      color: AppColors.headingCol(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),

            // Search Bar
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300, minWidth: 160),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Search purchased item or purchase ref...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onChanged: (val) => setState(() => _itemSearch = val.toLowerCase().trim()),
                      ),
                    ),
                    if (_itemSearch.isNotEmpty)
                      TextButton.icon(
                        icon: const Icon(Icons.clear, size: 14),
                        label: const Text('Reset'),
                        onPressed: () => setState(() => _itemSearch = ''),
                      ),
                  ],
                ),
                const Text(
                  'Item-wise audit sheet of all purchased goods',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Table of Purchased Items
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _itemSearch.isEmpty
                            ? 'No purchased item movements found yet.'
                            : 'No purchased items match your search.',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          child: Scrollbar(
                            thumbVisibility: true,
                            notificationPredicate: (notif) => notif.depth == 1,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                                child: DataTable(
                                  headingRowHeight: 34,
                                  dataRowMinHeight: 40,
                                  dataRowMaxHeight: 44,
                                  columns: const [
                                    DataColumn(label: Text('Date & Time', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Item Name (Purchased)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Quantity In (+)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Unit Wholesale Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Total Line Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Purchase Ref & Details', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                  rows: filtered.map((m) {
                                    final totalLineCost = m.unitCost.paisa * m.quantity;

                                    return DataRow(
                                      cells: [
                                        DataCell(Text(DateFormat('dd/MM/yyyy HH:mm').format(m.movementDate))),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.check_circle_outline, size: 15, color: Colors.green),
                                              const SizedBox(width: 6),
                                              Text(m.itemName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade50,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: Colors.green.shade200),
                                            ),
                                            child: Text(
                                              '+${m.quantity}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green.shade800,
                                              ),
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(m.unitCost.format())),
                                        DataCell(
                                          Text(
                                            Money.fromPaisa(totalLineCost).format(),
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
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
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
    );
  }

  Widget _metricChip({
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
