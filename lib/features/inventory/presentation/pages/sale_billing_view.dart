import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/item_issuance_dialog.dart';
import '../widgets/sale_receipt_dialog.dart';
import '../widgets/udhar_payment_dialog.dart';
import 'pos_sale_screen.dart';

class SaleBillingView extends ConsumerStatefulWidget {
  const SaleBillingView({super.key});

  @override
  ConsumerState<SaleBillingView> createState() => _SaleBillingViewState();
}

class _SaleBillingViewState extends ConsumerState<SaleBillingView> {
  int _viewMode = 0; // 0 = Sale Bills & Invoices, 1 = Item-wise Sold Record ("Kya Kya Sale Kiya"), 2 = School Issuances

  // Sale Bills filters
  String _posSearchQuery = '';
  String _posCustomerFilter = 'all'; // 'all', 'udhar', 'walk_in', 'student', 'staff'

  // Sold Items filters
  String _soldItemSearch = '';

  // Direct Issuances filters
  String _issuanceSearchQuery = '';
  String _recipientFilter = 'all'; // 'all', 'student', 'staff', 'customer'

  @override
  Widget build(BuildContext context) {
    final salesAsync = ref.watch(salesProvider);
    final movementsAsync = ref.watch(inventoryMovementsProvider);
    final issuancesAsync = ref.watch(itemIssuancesProvider);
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
          // Sub-Section Switcher & Header Bar (Compact & Responsive)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                'Sale Sheet (Invoices, POS & Sold Items Record)',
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
                        label: Text('Sale Invoices', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.outbox_outlined, size: 14),
                        label: Text('Sold Items Record', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: 2,
                        icon: Icon(Icons.assignment_outlined, size: 14),
                        label: Text('School Issuances', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: {_viewMode},
                    onSelectionChanged: (set) => setState(() => _viewMode = set.first),
                  ),
                  PrimaryButton(
                    label: 'POS Counter (F5)',
                    icon: Icons.point_of_sale,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PosSaleScreen()),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Direct Issue', style: TextStyle(fontSize: 11.5)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => showDialog<bool>(
                      context: context,
                      builder: (_) => const ItemIssuanceDialog(),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Sub-Section Content
          Expanded(
            child: _viewMode == 0
                ? _buildPosSalesList(context, salesAsync)
                : (_viewMode == 1
                    ? _buildSoldItemsRecordView(context, movementsAsync)
                    : _buildIssuancesList(context, issuancesAsync)),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 1. POS Sales Orders & Invoices (With Customer Udhaar / Credit Tracking)
  // ---------------------------------------------------------------------------

  Widget _buildPosSalesList(BuildContext context, AsyncValue<List<SaleRecord>> salesAsync) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    return salesAsync.when(
      data: (sales) {
        final totalSalesPaisa = sales.fold<int>(0, (acc, s) => acc + s.netAmount.paisa);
        final totalPaidPaisa = sales.fold<int>(0, (acc, s) => acc + s.paidAmount.paisa);
        final totalUdharPaisa = sales.fold<int>(0, (acc, s) => acc + s.dueAmount.paisa);
        final totalUdharCount = sales.where((s) => s.dueAmount.paisa > 0).length;

        final filtered = sales.where((s) {
          if (_posCustomerFilter == 'udhar') {
            if (s.dueAmount.paisa <= 0) return false;
          } else if (_posCustomerFilter != 'all' && s.customerType.toLowerCase() != _posCustomerFilter) {
            return false;
          }
          if (_posSearchQuery.isNotEmpty) {
            final invMatch = s.saleNumber.toLowerCase().contains(_posSearchQuery);
            final custMatch = s.customerName.toLowerCase().contains(_posSearchQuery);
            final phoneMatch = s.customerPhone != null && s.customerPhone!.toLowerCase().contains(_posSearchQuery);
            final notesMatch = s.notes != null && s.notes!.toLowerCase().contains(_posSearchQuery);
            if (!invMatch && !custMatch && !phoneMatch && !notesMatch) return false;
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
                      icon: Icons.point_of_sale,
                      label: 'Total Sales',
                      value: Money.fromPaisa(totalSalesPaisa).format(),
                      color: AppColors.accent,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.account_balance_wallet_outlined,
                      label: 'Cash/Inflow Collected',
                      value: Money.fromPaisa(totalPaidPaisa).format(),
                      color: Colors.green.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.warning_amber_rounded,
                      label: 'Customer Udhaar (Lena Hai)',
                      value: Money.fromPaisa(totalUdharPaisa).format(),
                      color: totalUdharCount > 0 ? Colors.red.shade700 : Colors.teal.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.receipt_long,
                      label: 'Orders Count',
                      value: '${sales.length} bills',
                      color: AppColors.headingCol(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),

            // Search & Filter Row (Compact & Responsive)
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
                        hintText: 'Search invoice #, customer, phone...',
                        prefixIcon: const Icon(Icons.search, size: 16),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      onChanged: (val) => setState(() => _posSearchQuery = val.toLowerCase().trim()),
                    ),
                  ),
                ),
                SegmentedButton<String>(
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  segments: [
                    ButtonSegment(value: 'all', label: Text('All (${sales.length})', style: const TextStyle(fontSize: 11))),
                    ButtonSegment(
                      value: 'udhar',
                      icon: const Icon(Icons.call_received_outlined, size: 13, color: Colors.red),
                      label: Text(
                        totalUdharCount > 0 ? 'Udhaar ($totalUdharCount)' : 'Udhaar (0)',
                        style: TextStyle(
                          fontSize: 11,
                          color: totalUdharCount > 0 ? Colors.red.shade800 : null,
                          fontWeight: totalUdharCount > 0 ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                    const ButtonSegment(value: 'walk_in', label: Text('Walk-in', style: TextStyle(fontSize: 11))),
                    const ButtonSegment(value: 'student', label: Text('Students', style: TextStyle(fontSize: 11))),
                    const ButtonSegment(value: 'staff', label: Text('Staff', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {_posCustomerFilter},
                  onSelectionChanged: (set) => setState(() => _posCustomerFilter = set.first),
                ),
                if (_posSearchQuery.isNotEmpty || _posCustomerFilter != 'all')
                  TextButton.icon(
                    icon: const Icon(Icons.clear, size: 13),
                    label: const Text('Reset', style: TextStyle(fontSize: 11)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() {
                      _posSearchQuery = '';
                      _posCustomerFilter = 'all';
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 6),

            // POS Sales Table
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _posSearchQuery.isEmpty && _posCustomerFilter == 'all'
                            ? 'No POS sales recorded yet.\nClick "Open POS Sale Counter (F5)" to record sales.'
                            : 'No orders match your search & filter.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.vertical,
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
                                    DataColumn(label: Text('Invoice #', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Date & Time', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Customer Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Type', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Total Bill', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Paid Amount', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Balance (Udhaar)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Payment Mode', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                  rows: filtered.map((s) {
                                    final isFullyPaid = s.dueAmount.isZero;
                                    final isUdhar = s.dueAmount.paisa > 0;

                                    return DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            s.saleNumber,
                                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
                                          ),
                                        ),
                                        DataCell(Text(DateFormat('dd/MM/yyyy HH:mm').format(s.saleDate))),
                                        DataCell(
                                          Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(s.customerName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                              if (s.customerPhone != null && s.customerPhone!.isNotEmpty)
                                                Text(
                                                  s.customerPhone!,
                                                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                                ),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: s.customerType == 'student'
                                                  ? Colors.blue.shade50
                                                  : (s.customerType == 'staff' ? Colors.purple.shade50 : Colors.teal.shade50),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              s.customerType.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: s.customerType == 'student'
                                                    ? Colors.blue.shade800
                                                    : (s.customerType == 'staff' ? Colors.purple.shade800 : Colors.teal.shade800),
                                              ),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            s.netAmount.format(),
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        DataCell(Text(s.paidAmount.format())),
                                        DataCell(
                                          StatusBadge(
                                            type: isFullyPaid ? StatusBadgeType.paid : StatusBadgeType.overdue,
                                            label: isFullyPaid ? 'Cleared (0)' : 'Udhaar: ${s.dueAmount.format()}',
                                          ),
                                        ),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.grey.shade100,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: Colors.grey.shade300),
                                            ),
                                            child: Text(
                                              s.paymentMode.toUpperCase(),
                                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.receipt_long, color: AppColors.accent, size: 20),
                                                tooltip: 'View & Print Receipt',
                                                onPressed: () => showDialog<void>(
                                                  context: context,
                                                  builder: (_) => SaleReceiptDialog(sale: s),
                                                ),
                                              ),
                                              if (isUdhar) ...[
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
                                                      builder: (_) => UdharPaymentDialog(sale: s),
                                                    );
                                                    if (paid ?? false) {
                                                      ref.invalidate(salesProvider);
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
  // 2. Sold Items Record Sheet ("Kya Kya Sale Kiya")
  // ---------------------------------------------------------------------------

  Widget _buildSoldItemsRecordView(BuildContext context, AsyncValue<List<InventoryMovement>> movementsAsync) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    return movementsAsync.when(
      data: (movements) {
        // Filter only Stock Out movements which come from Sales or Issuances
        final soldItems = movements.where((m) => m.movementType == 'out').toList();
        final totalUnitsSold = soldItems.fold<int>(0, (acc, m) => acc + m.quantity);

        final filtered = soldItems.where((m) {
          if (_soldItemSearch.isNotEmpty) {
            final nameMatch = m.itemName.toLowerCase().contains(_soldItemSearch);
            final reasonMatch = m.reason.toLowerCase().contains(_soldItemSearch);
            final refMatch = m.referenceNumber != null && m.referenceNumber!.toLowerCase().contains(_soldItemSearch);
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
                      icon: Icons.outbox_outlined,
                      label: 'Total Stock Out (Sold)',
                      value: '-$totalUnitsSold units',
                      color: Colors.orange.shade700,
                    ),
                    _vDivider(borderColor),
                    _metricChip(
                      icon: Icons.format_list_bulleted,
                      label: 'Sold Line Records',
                      value: '${soldItems.length} transactions',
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
                          hintText: 'Search sold item, customer, invoice ref...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onChanged: (val) => setState(() => _soldItemSearch = val.toLowerCase().trim()),
                      ),
                    ),
                    if (_soldItemSearch.isNotEmpty)
                      TextButton.icon(
                        icon: const Icon(Icons.clear, size: 14),
                        label: const Text('Reset'),
                        onPressed: () => setState(() => _soldItemSearch = ''),
                      ),
                  ],
                ),
                const Text(
                  'Item-wise audit sheet of all sold/dispatched stock',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Table of Sold Items
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _soldItemSearch.isEmpty
                            ? 'No sold item movements found yet.'
                            : 'No sold items match your search.',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) => Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.vertical,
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
                                    DataColumn(label: Text('Item Name (Sold)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Quantity Out (-)', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Unit Rate', style: TextStyle(fontWeight: FontWeight.bold))),
                                    DataColumn(label: Text('Sale Reference & Customer', style: TextStyle(fontWeight: FontWeight.bold))),
                                  ],
                                  rows: filtered.map((m) {
                                    return DataRow(
                                      cells: [
                                        DataCell(Text(DateFormat('dd/MM/yyyy HH:mm').format(m.movementDate))),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.arrow_circle_up_outlined, size: 15, color: Colors.orange),
                                              const SizedBox(width: 6),
                                              Text(m.itemName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.orange.shade50,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: Colors.orange.shade200),
                                            ),
                                            child: Text(
                                              '-${m.quantity}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Colors.orange.shade800,
                                              ),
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
  // 3. Direct Student & Staff Issuances (School Internal)
  // ---------------------------------------------------------------------------

  Widget _buildIssuancesList(BuildContext context, AsyncValue<List<ItemIssuance>> issuancesAsync) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter bar
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280, minWidth: 160),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search by item, person or reason...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onChanged: (val) => setState(() => _issuanceSearchQuery = val.toLowerCase().trim()),
              ),
            ),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'all', label: Text('All')),
                ButtonSegment(value: 'student', label: Text('Students')),
                ButtonSegment(value: 'staff', label: Text('Staff')),
                ButtonSegment(value: 'customer', label: Text('Direct Cash')),
              ],
              selected: {_recipientFilter},
              onSelectionChanged: (set) => setState(() => _recipientFilter = set.first),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // DataTable with Dual-Axis Scrolling
        Expanded(
          child: issuancesAsync.when(
            data: (issuances) {
              final filtered = issuances.where((iss) {
                if (_recipientFilter != 'all') {
                  if (_recipientFilter == 'customer') {
                    if (iss.recipientType.toLowerCase() != 'customer' &&
                        !iss.reason.toLowerCase().contains('walk-in') &&
                        !iss.reason.toLowerCase().contains('customer')) {
                      return false;
                    }
                  } else if (iss.recipientType.toLowerCase() != _recipientFilter) {
                    return false;
                  }
                }
                if (_issuanceSearchQuery.isNotEmpty) {
                  final itemMatch = iss.itemName.toLowerCase().contains(_issuanceSearchQuery);
                  final reasonMatch = iss.reason.toLowerCase().contains(_issuanceSearchQuery);
                  final recMatch = iss.recipientType.toLowerCase().contains(_issuanceSearchQuery);
                  if (!itemMatch && !reasonMatch && !recMatch) return false;
                }
                return true;
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Text(
                    _issuanceSearchQuery.isEmpty && _recipientFilter == 'all'
                        ? 'No direct school issuances recorded yet.\nClick "Direct Issue Item" to sell books or uniforms to students.'
                        : 'No matching records found.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                );
              }

              return LayoutBuilder(
                builder: (context, constraints) => Scrollbar(
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.vertical,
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
                              DataColumn(label: Text('Item Name', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Quantity', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Sold / Issued To', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Unit Rate', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Total Sale', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Payment Method', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Purpose / Remarks', style: TextStyle(fontWeight: FontWeight.bold))),
                            ],
                            rows: filtered.map((iss) {
                              final isStudent = iss.recipientType.toLowerCase() == 'student';
                              final isStaff = iss.recipientType.toLowerCase() == 'staff';
                              final isVoucher = iss.feeVoucherId != null;

                              return DataRow(
                                cells: [
                                  DataCell(Text(DateFormat('dd/MM/yyyy HH:mm').format(iss.issuedDate))),
                                  DataCell(
                                    Text(
                                      iss.itemName,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.accent.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${iss.quantity} pcs',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isStudent
                                              ? Icons.school_outlined
                                              : (isStaff ? Icons.badge_outlined : Icons.person_outline),
                                          size: 16,
                                          color: isStudent
                                              ? Colors.blue.shade700
                                              : (isStaff ? Colors.purple.shade700 : Colors.teal.shade700),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          isStudent
                                              ? 'Student'
                                              : (isStaff ? 'Staff Member' : 'Walk-in Buyer'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: isStudent
                                                ? Colors.blue.shade800
                                                : (isStaff ? Colors.purple.shade800 : Colors.teal.shade800),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  DataCell(Text(iss.unitPrice.format())),
                                  DataCell(
                                    Text(
                                      iss.totalCharge.format(),
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
                                    ),
                                  ),
                                  DataCell(
                                    isVoucher
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.blue.shade50,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: Colors.blue.shade200),
                                            ),
                                            child: Text(
                                              'Voucher #VCH-${iss.feeVoucherId}',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                                            ),
                                          )
                                        : Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade50,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: Colors.green.shade200),
                                            ),
                                            child: Text(
                                              'Direct Cash Sale',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                                            ),
                                          ),
                                  ),
                                  DataCell(
                                    Text(
                                      iss.reason,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppColors.textMuted),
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
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Error: $err')),
          ),
        ),
      ],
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
