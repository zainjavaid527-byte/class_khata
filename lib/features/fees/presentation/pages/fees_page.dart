/// Main Fees Management Page.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/printing/pdf_document_service.dart';
import '../../../../shared/widgets/pdf_print_preview_dialog.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../academics/presentation/providers/academic_providers.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../../students/domain/entities/student_entities.dart';
import '../../../students/presentation/providers/student_providers.dart';
import '../../domain/entities/fee_entities.dart';
import '../providers/fee_providers.dart';
import '../widgets/fee_collection_wizard.dart';
import '../widgets/receipt_dialog.dart';
import '../widgets/voucher_generate_dialog.dart';
import '../widgets/fee_dues_broadcast_dialog.dart';

class FeesPage extends ConsumerStatefulWidget {
  const FeesPage({super.key});

  @override
  ConsumerState<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends ConsumerState<FeesPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? AppColors.darkTextPrimary : AppColors.heading;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header & Action Bar (Responsive Wrap)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Fee Management',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: headingColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Vouchers, 3-step fee collection, receipts, and 30/60/90 days aging.',
                      style: TextStyle(color: textMutedColor, fontSize: 12),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.campaign, size: 15),
                      label: const Text('10th Dues Reminders', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.warning,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const FeeDuesBroadcastDialog(),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.receipt, size: 15),
                      label: const Text('Generate Vouchers', style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.accent),
                        foregroundColor: isDark ? AppColors.darkTextPrimary : AppColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const VoucherGenerateDialog(),
                      ),
                    ),
                    PrimaryButton(
                      label: 'Collect Fee',
                      icon: Icons.payments,
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const FeeCollectionWizard(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Tab bar
            Container(
              height: 38,
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: isDark ? AppColors.accentLight : AppColors.accent,
                unselectedLabelColor: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                indicatorColor: isDark ? AppColors.accentLight : AppColors.accent,
                indicatorWeight: 2.5,
                tabs: const [
                  Tab(text: 'Vouchers & Ledger'),
                  Tab(text: 'Defaulter Aging (30/60/90d)'),
                  Tab(text: 'Approvals & Adjustments'),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildVouchersTab(),
                  _buildDefaulterAgingTab(),
                  _buildApprovalsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Vouchers & Ledger
  // ---------------------------------------------------------------------------

  Future<void> _previewVoucher(FeeVoucher voucher) async {
    final academy = ref.read(academyProfileProvider).valueOrNull;
    final academicData = ref.read(academicDataProvider).valueOrNull;
    final batch = academicData?.batches.where((b) => b.id == voucher.batchId).firstOrNull;
    final batchName = batch?.name ?? 'Class / Batch';

    // Fetch student info
    final studentRepo = ref.read(studentRepositoryProvider);
    final studentRes = await studentRepo.getStudentById(voucher.studentId);
    final student = studentRes.fold(onSuccess: (s) => s, onFailure: (_) => null);
    final studentName = student?.name ?? 'Student #${voucher.studentId}';
    final rollNumber = student?.rollNumber;

    if (!mounted) return;

    PdfPrintPreviewDialog.show(
      context,
      title: 'Fee Voucher Preview (${voucher.voucherNumber})',
      pdfFileName: '${voucher.voucherNumber}.pdf',
      buildPdf: (format) => PdfDocumentService.generateFeeVoucherPdf(
        voucher: voucher,
        studentName: studentName,
        rollNumber: rollNumber,
        batchName: batchName,
        academyName: academy?.name ?? 'School Management System',
        academyPhone: academy?.phone,
        academyAddress: academy?.address,
        format: format,
      ),
    );
  }

  Future<void> _shareVoucherWhatsApp(FeeVoucher voucher) async {
    final academy = ref.read(academyProfileProvider).valueOrNull;
    final academicData = ref.read(academicDataProvider).valueOrNull;
    final batch = academicData?.batches.where((b) => b.id == voucher.batchId).firstOrNull;
    final batchName = batch?.name ?? 'Class / Section';

    final studentRepo = ref.read(studentRepositoryProvider);
    final studentRes = await studentRepo.getStudentById(voucher.studentId);
    final student = studentRes.fold(onSuccess: (s) => s, onFailure: (_) => null);

    if (student == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Student details not found.')),
      );
      return;
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (_) => ReceiptDialog(
        voucher: voucher,
        studentName: student.name,
        guardianPhone: student.guardianPhone,
        voucherNumber: voucher.voucherNumber,
        rollNumber: student.rollNumber,
        batchName: batchName,
        academyName: academy?.name ?? 'School Management System',
        academyPhone: academy?.phone,
        academyAddress: academy?.address,
      ),
    );
  }

  Future<void> _previewAllVouchers(List<FeeVoucher> vouchers) async {
    if (vouchers.isEmpty) return;
    final academy = ref.read(academyProfileProvider).valueOrNull;
    final academicData = ref.read(academicDataProvider).valueOrNull;
    final filterState = ref.read(voucherFilterProvider);
    final batch = filterState.batchId != null
        ? academicData?.batches.where((b) => b.id == filterState.batchId).firstOrNull
        : null;
    final batchName = batch?.name ?? 'School Classes';
    final batchNamesById = <int, String>{
      if (academicData != null)
        for (final b in academicData.batches) b.id: b.name,
    };

    // Fetch student mappings
    final studentsRes = await ref.read(studentRepositoryProvider).getStudents();
    final students = studentsRes.fold(onSuccess: (s) => s, onFailure: (_) => <Student>[]);
    final studentNamesMap = {for (final s in students) s.id: s.name};
    final studentRollsMap = {for (final s in students) s.id: s.rollNumber};

    if (!mounted) return;

    PdfPrintPreviewDialog.show(
      context,
      title: 'Batch Vouchers Preview (${vouchers.length} vouchers)',
      pdfFileName: 'batch_vouchers_${filterState.monthYear ?? "all"}.pdf',
      buildPdf: (format) => PdfDocumentService.generateBatchVouchersPdf(
        vouchers: vouchers,
        studentNames: studentNamesMap,
        studentRolls: studentRollsMap,
        batchName: batchName,
        batchNamesById: batchNamesById,
        academyName: academy?.name ?? 'School Management System',
        academyPhone: academy?.phone,
        academyAddress: academy?.address,
      ),
    );
  }

  Widget _buildVouchersTab() {
    final vouchersAsync = ref.watch(vouchersListProvider);
    final academicDataAsync = ref.watch(academicDataProvider);
    final filterState = ref.watch(voucherFilterProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter bar (Responsive Wrap)
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 38,
                  child: academicDataAsync.when(
                    data: (data) => DropdownButtonFormField<int?>(
                      initialValue: filterState.batchId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Filter Batch',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      items: [
                        const DropdownMenuItem(child: Text('All Batches', style: TextStyle(fontSize: 12))),
                        ...data.batches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name, style: const TextStyle(fontSize: 12)))),
                      ],
                      onChanged: (val) => ref.read(voucherFilterProvider.notifier).setBatchId(val),
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ),
                SizedBox(
                  width: 180,
                  height: 38,
                  child: DropdownButtonFormField<VoucherStatus?>(
                    initialValue: filterState.status,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    items: const [
                      DropdownMenuItem(child: Text('All Statuses', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: VoucherStatus.unpaid, child: Text('Unpaid', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: VoucherStatus.partial, child: Text('Partial', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: VoucherStatus.paid, child: Text('Paid', style: TextStyle(fontSize: 12))),
                      DropdownMenuItem(value: VoucherStatus.overdue, child: Text('Overdue', style: TextStyle(fontSize: 12))),
                    ],
                    onChanged: (val) => ref.read(voucherFilterProvider.notifier).setStatus(val),
                  ),
                ),
                if (vouchersAsync.valueOrNull?.isNotEmpty ?? false)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.print_outlined, size: 15),
                    label: Text('Preview All (${vouchersAsync.value!.length})', style: const TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => _previewAllVouchers(vouchersAsync.value!),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Vouchers Table (Dual-Axis Scrollable)
        Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            child: vouchersAsync.when(
              data: (vouchers) {
                if (vouchers.isEmpty) {
                  return const Center(child: Text('No vouchers generated yet. Click "Generate Vouchers" above.'));
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    return Scrollbar(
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
                                headingRowHeight: 38,
                                dataRowMinHeight: 40,
                                dataRowMaxHeight: 44,
                                columns: const [
                                  DataColumn(label: Text('Voucher #')),
                                  DataColumn(label: Text('Month')),
                                  DataColumn(label: Text('Due Date')),
                                  DataColumn(label: Text('Base Fee')),
                                  DataColumn(label: Text('Carry Over')),
                                  DataColumn(label: Text('Total Due')),
                                  DataColumn(label: Text('Paid')),
                                  DataColumn(label: Text('Status')),
                                  DataColumn(label: Text('Action')),
                                ],
                                rows: vouchers.map((v) {
                                  return DataRow(
                                    cells: [
                                      DataCell(Text(v.voucherNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                                      DataCell(Text(v.monthYear)),
                                      DataCell(Text('${v.dueDate.day}/${v.dueDate.month}/${v.dueDate.year}')),
                                      DataCell(Text(v.baseAmount.format())),
                                      DataCell(Text(v.carryForward.isZero ? '-' : v.carryForward.format())),
                                      DataCell(Text(v.totalDue.format(), style: const TextStyle(fontWeight: FontWeight.bold))),
                                      DataCell(Text(v.amountPaid.format())),
                                      DataCell(
                                        StatusBadge(
                                          type: switch (v.status) {
                                            VoucherStatus.paid => StatusBadgeType.paid,
                                            VoucherStatus.partial => StatusBadgeType.partial,
                                            VoucherStatus.overdue => StatusBadgeType.overdue,
                                            _ => StatusBadgeType.pending,
                                          },
                                          label: v.status.name.toUpperCase(),
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.print_outlined, size: 18, color: AppColors.accent),
                                              tooltip: 'Preview & Print 2-Copy Voucher (School & Student)',
                                              onPressed: () => _previewVoucher(v),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.share, size: 18, color: Color(0xFF25D366)),
                                              tooltip: 'Send WhatsApp Digital Receipt with Calculations',
                                              onPressed: () => _shareVoucherWhatsApp(v),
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
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err', style: const TextStyle(color: AppColors.overdue))),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Defaulter Aging (30 / 60 / 90+ Days)
  // ---------------------------------------------------------------------------

  Widget _buildDefaulterAgingTab() {
    final agingAsync = ref.watch(defaulterAgingProvider);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                const Text(
                  'Defaulter Aging Report (30 / 60 / 90 Days)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.campaign, size: 14),
                      label: const Text('Send 10th Dues Reminders', style: TextStyle(fontSize: 11.5)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.warning,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const FeeDuesBroadcastDialog(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 18),
                      tooltip: 'Refresh',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => ref.invalidate(defaulterAgingProvider),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 12),
            Expanded(
              child: agingAsync.when(
                data: (records) {
                  if (records.isEmpty) {
                    return const Center(child: Text('No overdue records found. All accounts up to date!'));
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      return Scrollbar(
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
                                  headingRowHeight: 38,
                                  dataRowMinHeight: 40,
                                  dataRowMaxHeight: 44,
                                  columns: const [
                                    DataColumn(label: Text('Roll No')),
                                    DataColumn(label: Text('Student Name')),
                                    DataColumn(label: Text('Batch')),
                                    DataColumn(label: Text('Guardian Phone')),
                                    DataColumn(label: Text('Total Overdue')),
                                    DataColumn(label: Text('Days Overdue')),
                                    DataColumn(label: Text('Aging Category')),
                                  ],
                                  rows: records.map((rec) {
                                    return DataRow(
                                      cells: [
                                        DataCell(Text(rec.rollNumber, style: const TextStyle(fontWeight: FontWeight.bold))),
                                        DataCell(Text(rec.studentName)),
                                        DataCell(Text(rec.batchName)),
                                        DataCell(Text(rec.guardianPhone)),
                                        DataCell(
                                          Text(
                                            rec.totalOverdue.format(),
                                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.overdue),
                                          ),
                                        ),
                                        DataCell(Text('${rec.daysOverdue} days')),
                                        DataCell(
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: rec.daysOverdue >= 60 ? AppColors.overdueBg : AppColors.pendingBg,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              rec.bucket,
                                              style: TextStyle(
                                                color: rec.daysOverdue >= 60 ? AppColors.overdue : AppColors.pending,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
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
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Approvals & Adjustments (Maker-Checker)
  // ---------------------------------------------------------------------------

  Widget _buildApprovalsTab() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Maker-Checker Fee Adjustments & Waivers',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(height: 4),
            Text(
              'Financial security rule: waivers, refunds, and cancellations require an independent checker approval.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            Divider(height: 24),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_user_outlined, size: 48, color: AppColors.accent),
                    SizedBox(height: 12),
                    Text(
                      'No pending approval requests.',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
