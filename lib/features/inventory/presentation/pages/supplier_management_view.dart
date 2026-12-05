import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../providers/inventory_providers.dart';
import '../widgets/supplier_dialog.dart';

class SupplierManagementView extends ConsumerStatefulWidget {
  const SupplierManagementView({super.key});

  @override
  ConsumerState<SupplierManagementView> createState() => _SupplierManagementViewState();
}

class _SupplierManagementViewState extends ConsumerState<SupplierManagementView> {
  String _searchQuery = '';
  String _filter = 'all'; // 'all', 'payable', 'cleared'

  @override
  Widget build(BuildContext context) {
    final suppliersAsync = ref.watch(suppliersProvider);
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
          // Header & Top Actions (Compact & Responsive)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                'Suppliers Directory & Khata Ledger',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.headingCol(context),
                ),
              ),
              PrimaryButton(
                label: 'Add New Supplier',
                icon: Icons.person_add_alt_1_outlined,
                onPressed: () async {
                  final created = await showDialog<bool>(
                    context: context,
                    builder: (_) => const SupplierFormDialog(),
                  );
                  if (created ?? false) {
                    ref.invalidate(suppliersProvider);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Suppliers Content
          Expanded(
            child: suppliersAsync.when(
              data: (suppliers) {
                final totalSuppliers = suppliers.length;
                final totalPayablePaisa = suppliers.fold(0, (acc, s) => acc + s.currentBalance.paisa);
                final payableCount = suppliers.where((s) => s.currentBalance.paisa > 0).length;
                final clearedCount = totalSuppliers - payableCount;

                final filtered = suppliers.where((s) {
                  if (_filter == 'payable' && s.currentBalance.paisa <= 0) return false;
                  if (_filter == 'cleared' && s.currentBalance.paisa > 0) return false;
                  if (_searchQuery.isNotEmpty) {
                    final nameMatch = s.name.toLowerCase().contains(_searchQuery);
                    final phoneMatch = s.phone != null && s.phone!.contains(_searchQuery);
                    final contactMatch = s.contactPerson != null && s.contactPerson!.toLowerCase().contains(_searchQuery);
                    final addressMatch = s.address != null && s.address!.toLowerCase().contains(_searchQuery);
                    if (!nameMatch && !phoneMatch && !contactMatch && !addressMatch) return false;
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
                              icon: Icons.store_outlined,
                              label: 'Total Suppliers',
                              value: '$totalSuppliers active',
                              color: AppColors.headingCol(context),
                            ),
                            _vDivider(borderColor),
                            _metricChip(
                              icon: Icons.warning_amber_rounded,
                              label: 'Supplier Udhaar (Dena Hai)',
                              value: Money.fromPaisa(totalPayablePaisa).format(),
                              color: payableCount > 0 ? Colors.orange.shade800 : Colors.green.shade700,
                            ),
                            _vDivider(borderColor),
                            _metricChip(
                              icon: Icons.check_circle_outline,
                              label: 'Cleared Accounts',
                              value: '$clearedCount settled',
                              color: Colors.green.shade700,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Filter & Search Toolbar (Compact & Responsive)
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 280,
                          height: 32,
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Search supplier by name, phone...',
                              prefixIcon: const Icon(Icons.search, size: 16),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                            onChanged: (val) => setState(() => _searchQuery = val.toLowerCase().trim()),
                          ),
                        ),
                        SegmentedButton<String>(
                          style: SegmentedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          segments: [
                            ButtonSegment(value: 'all', label: Text('All ($totalSuppliers)', style: const TextStyle(fontSize: 11))),
                            ButtonSegment(
                              value: 'payable',
                              icon: const Icon(Icons.call_made_outlined, size: 13, color: Colors.orange),
                              label: Text(
                                payableCount > 0 ? 'Udhaar ($payableCount)' : 'Udhaar (0)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: payableCount > 0 ? Colors.orange.shade900 : null,
                                  fontWeight: payableCount > 0 ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                            ButtonSegment(
                              value: 'cleared',
                              icon: const Icon(Icons.check_circle_outline, size: 13, color: Colors.green),
                              label: Text('Cleared ($clearedCount)', style: const TextStyle(fontSize: 11)),
                            ),
                          ],
                          selected: {_filter},
                          onSelectionChanged: (set) => setState(() => _filter = set.first),
                        ),
                        if (_searchQuery.isNotEmpty || _filter != 'all')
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
                              _filter = 'all';
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Suppliers DataTable
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                _searchQuery.isEmpty && _filter == 'all'
                                    ? 'No suppliers registered yet.\nClick "Add New Supplier" to create your first vendor.'
                                    : 'No suppliers match your search & filter.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.textMuted),
                              ),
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
                                      DataColumn(label: Text('Supplier Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Contact Person', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Phone Number', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Address', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Opening Balance', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Current Balance (Dena Hai)', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                      DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                    ],
                                    rows: filtered.map((s) {
                                      final hasPayable = s.currentBalance.paisa > 0;

                                      return DataRow(
                                        cells: [
                                          DataCell(
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                CircleAvatar(
                                                  radius: 14,
                                                  backgroundColor: AppColors.accent.withValues(alpha: 0.1),
                                                  child: const Icon(Icons.store_outlined, size: 15, color: AppColors.accent),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                          ),
                                          DataCell(Text(s.contactPerson ?? '-')),
                                          DataCell(Text(s.phone ?? '-')),
                                          DataCell(
                                            Text(
                                              s.address ?? '-',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          DataCell(Text(s.openingBalance.format())),
                                          DataCell(
                                            Text(
                                              s.currentBalance.format(),
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: hasPayable ? Colors.orange.shade900 : Colors.green.shade800,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            StatusBadge(
                                              type: hasPayable ? StatusBadgeType.overdue : StatusBadgeType.paid,
                                              label: hasPayable ? 'Payable: ${s.currentBalance.format()}' : 'Cleared (0)',
                                            ),
                                          ),
                                          DataCell(
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (hasPayable) ...[
                                                  ElevatedButton.icon(
                                                    icon: const Icon(Icons.payment, size: 13),
                                                    label: const Text('Pay', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.red.shade700,
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                      minimumSize: Size.zero,
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                    ),
                                                    onPressed: () async {
                                                      final paid = await showDialog<bool>(
                                                        context: context,
                                                        builder: (_) => SupplierPaymentDialog(preselectedSupplierId: s.id),
                                                      );
                                                      if (paid ?? false) {
                                                        ref.invalidate(suppliersProvider);
                                                        ref.invalidate(supplierLedgerProvider(s.id));
                                                      }
                                                    },
                                                  ),
                                                  const SizedBox(width: 6),
                                                ],
                                                OutlinedButton.icon(
                                                  icon: const Icon(Icons.receipt_long_outlined, size: 14),
                                                  label: const Text('Statement', style: TextStyle(fontSize: 11)),
                                                  style: OutlinedButton.styleFrom(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                    minimumSize: Size.zero,
                                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                  ),
                                                  onPressed: () => showDialog<void>(
                                                    context: context,
                                                    builder: (_) => SupplierLedgerDialog(supplier: s),
                                                  ),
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
                            ),
                    ),
                  ],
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
