/// Main Payroll Page for staff, salary runs, advances, and payslips.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import '../../../../app/providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../core/printing/pdf_document_service.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/pdf_print_preview_dialog.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../domain/entities/payroll_entities.dart';
import '../../domain/entities/staff_profile.dart';
import '../../domain/services/staff_profile_service.dart';
import '../providers/payroll_providers.dart';
import '../widgets/advance_form_dialog.dart';
import '../widgets/payslip_dialog.dart';
import '../widgets/quick_add_staff_dialog.dart';
import '../widgets/salary_structure_dialog.dart';
import '../widgets/staff_form_dialog.dart';
import '../widgets/staff_terms_editor_dialog.dart';

class PayrollPage extends ConsumerStatefulWidget {
  const PayrollPage({super.key});

  @override
  ConsumerState<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends ConsumerState<PayrollPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _isGeneratingRuns = false;
  String _payrollFilter = 'all'; // 'all', 'paid', 'pending'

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

  Future<void> _openQuickAddStaffDialog() async {
    final staff = await showDialog<StaffMember>(
      context: context,
      builder: (_) => const QuickAddStaffDialog(),
    );
    if (staff != null && mounted) {
      ref.invalidate(staffListProvider);
      ref.invalidate(payrollRunsListProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Staff member "${staff.name}" added successfully with salary structure!'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  Future<void> _openAddStaffDialog() async {
    final result = await showDialog<dynamic>(
      context: context,
      builder: (_) => const StaffFormDialog(),
    );
    if (result is Map && result['print'] == true) {
      final staff = result['staff'] as StaffMember;
      final profile = result['profile'] as StaffProfile;
      if (mounted) {
        _printStaffDossier(staff, profile);
      }
    }
  }

  Future<void> _printStaffDossier(StaffMember staff, [StaffProfile? profile]) async {
    final db = ref.read(appDatabaseProvider);
    final loadedProfile = profile ?? await StaffProfileService.getProfile(db: db, staffId: staff.id);
    final academy = ref.read(academyProfileProvider).valueOrNull;
    final schoolTerms = await StaffProfileService.getSchoolTerms(db);

    if (!mounted) return;

    PdfPrintPreviewDialog.show(
      context,
      title: 'Staff Dossier & Employment Agreement (${staff.staffCode})',
      pdfFileName: 'Staff_${staff.staffCode}_Dossier.pdf',
      initialFormat: PdfPageFormat.a4,
      pageFormats: {'A4': PdfPageFormat.a4},
      buildPdf: (format) => PdfDocumentService.generateStaffJoiningDossierPdf(
        staff: staff,
        profile: loadedProfile,
        academyName: academy?.name ?? 'ClassKhata Academy',
        academyTagline: academy?.tagline,
        academyPhone: academy?.phone,
        academyAddress: academy?.address,
        logoPath: academy?.logoPath,
        schoolTerms: schoolTerms,
        format: format,
      ),
    );
  }

  Future<void> _runMonthlyPayroll() async {
    final staffList = await ref.read(staffListProvider.future);
    if (staffList.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cannot generate payroll: No staff members registered. Please add staff members first using "Quick Add Staff".'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isGeneratingRuns = true);
    final month = ref.read(selectedPayrollMonthProvider);
    final currentUser = ref.read(authSessionNotifierProvider);
    final runUseCase = ref.read(runMonthlyPayrollUseCaseProvider);

    final res = await runUseCase(
      userPermissions: currentUser?.permissions ?? {Permission.payrollRun},
      monthYear: month,
      createdBy: currentUser?.id ?? 2,
    );

    if (!mounted) return;
    setState(() => _isGeneratingRuns = false);

    res.fold(
      onSuccess: (count) {
        ref.invalidate(payrollRunsListProvider);
        ref.invalidate(staffAdvancesListProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(count > 0
                ? 'Generated $count payroll records for $month.'
                : 'All staff members are already up to date for $month.'),
            backgroundColor: count > 0 ? Colors.green.shade700 : Colors.blue.shade700,
          ),
        );
      },
      onFailure: (f) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${f.message}'), backgroundColor: Colors.red),
        );
      },
    );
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
                      'Payroll & Staff Management',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: headingColor),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Staff profiles, salary structures, advances, monthly payroll runs, and payslips.',
                      style: TextStyle(color: textMutedColor, fontSize: 12),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.gavel, size: 14),
                      label: const Text('Staff Terms & Rules', style: TextStyle(fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.accent),
                        foregroundColor: isDark ? AppColors.darkTextPrimary : AppColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog<bool>(
                        context: context,
                        builder: (_) => const StaffTermsEditorDialog(),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.money_off, size: 14),
                      label: const Text('Issue Advance', style: TextStyle(fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.accent),
                        foregroundColor: isDark ? AppColors.darkTextPrimary : AppColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => showDialog<bool>(
                        context: context,
                        builder: (_) => const AdvanceFormDialog(),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.description_outlined, size: 14),
                      label: const Text('Full Dossier', style: TextStyle(fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _openAddStaffDialog,
                    ),
                    PrimaryButton(
                      label: 'Quick Add Staff',
                      icon: Icons.flash_on,
                      onPressed: _openQuickAddStaffDialog,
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
                  Tab(text: 'Monthly Payroll Register'),
                  Tab(text: 'Staff Directory'),
                  Tab(text: 'Salary Advances'),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPayrollRegisterTab(),
                  _buildStaffDirectoryTab(),
                  _buildAdvancesTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Monthly Payroll Register
  // ---------------------------------------------------------------------------
  Widget _buildPayrollRegisterTab() {
    final runsAsync = ref.watch(payrollRunsListProvider);
    final selectedMonth = ref.watch(selectedPayrollMonthProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? AppColors.darkTextPrimary : AppColors.heading;
    final textMutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;

    return runsAsync.when(
      data: (runs) {
        // Compute payroll metrics
        int totalPayrollPaisa = 0;
        int totalGrossPaisa = 0;
        int totalPaidPaisa = 0;
        int totalPendingPaisa = 0;
        int totalAdvanceRecoveryPaisa = 0;
        int paidCount = 0;
        int pendingCount = 0;

        for (final r in runs) {
          totalGrossPaisa += (r.baseSalary + r.allowances).paisa;
          totalPayrollPaisa += r.netSalary.paisa;
          totalAdvanceRecoveryPaisa += r.advanceRecovery.paisa;
          if (r.isPaid) {
            totalPaidPaisa += r.netSalary.paisa;
            paidCount++;
          } else {
            totalPendingPaisa += r.netSalary.paisa;
            pendingCount++;
          }
        }

        final displayedRuns = runs.where((r) {
          if (_payrollFilter == 'paid') return r.isPaid;
          if (_payrollFilter == 'pending') return !r.isPaid;
          return true;
        }).toList();

        Widget buildKpiCard({
          required String title,
          required String value,
          required String subtitle,
          required IconData icon,
          required Color color,
          VoidCallback? onTap,
          bool isSelected = false,
        }) {
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected ? color : AppColors.borderCol(context),
                  width: isSelected ? 1.6 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: textMutedColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: headingColor,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 10,
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        return Column(
          children: [
            // Top Analytics KPI Summary Cards (Scrollable horizontal strip)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  buildKpiCard(
                    title: 'Total Monthly Payroll',
                    value: Money(totalPayrollPaisa).format(),
                    subtitle: 'Gross: ${Money(totalGrossPaisa).format()}',
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.accent,
                    onTap: () => setState(() => _payrollFilter = 'all'),
                    isSelected: _payrollFilter == 'all',
                  ),
                  const SizedBox(width: 8),
                  buildKpiCard(
                    title: 'Paid Salaries',
                    value: Money(totalPaidPaisa).format(),
                    subtitle: '$paidCount Staff Disbursed',
                    icon: Icons.check_circle_outline,
                    color: Colors.green,
                    onTap: () => setState(() => _payrollFilter = 'paid'),
                    isSelected: _payrollFilter == 'paid',
                  ),
                  const SizedBox(width: 8),
                  buildKpiCard(
                    title: 'Pending Disbursement',
                    value: Money(totalPendingPaisa).format(),
                    subtitle: '$pendingCount Staff Pending',
                    icon: Icons.pending_actions_outlined,
                    color: Colors.orange.shade800,
                    onTap: () => setState(() => _payrollFilter = 'pending'),
                    isSelected: _payrollFilter == 'pending',
                  ),
                  const SizedBox(width: 8),
                  buildKpiCard(
                    title: 'Advance Deductions',
                    value: Money(totalAdvanceRecoveryPaisa).format(),
                    subtitle: 'Total Recovered',
                    icon: Icons.price_check_outlined,
                    color: Colors.deepPurple,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Controls & Filter Bar (Responsive Wrap)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.borderCol(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_month, size: 15, color: AppColors.accent),
                          const SizedBox(width: 6),
                          const Text('Month: ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          DropdownButton<String>(
                            value: selectedMonth,
                            isDense: true,
                            underline: const SizedBox.shrink(),
                            style: TextStyle(fontSize: 12, color: headingColor),
                            items: List.generate(12, (i) {
                              final now = DateTime.now();
                              final dt = DateTime(now.year, now.month - i, 1);
                              final val = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
                              return DropdownMenuItem(value: val, child: Text(val));
                            }),
                            onChanged: (val) {
                              if (val != null) {
                                ref.read(selectedPayrollMonthProvider.notifier).state = val;
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      icon: _isGeneratingRuns
                          ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.calculate, size: 15),
                      label: const Text('Run Monthly Payroll', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _isGeneratingRuns ? null : _runMonthlyPayroll,
                    ),
                  ],
                ),
                // Status Filter Segment
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borderCol(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildFilterChip('All (${runs.length})', 'all'),
                      _buildFilterChip('Paid ($paidCount)', 'paid'),
                      _buildFilterChip('Pending ($pendingCount)', 'pending'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Table Body
            Expanded(
              child: runs.isEmpty
                  ? Center(
                      child: () {
                        final staffList = ref.watch(staffListProvider).asData?.value ?? [];
                        if (staffList.isEmpty) {
                          return Container(
                            constraints: const BoxConstraints(maxWidth: 480),
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: AppColors.cardBg(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.borderCol(context)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: const BoxDecoration(
                                    color: AppColors.accentLight,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.people_outline, size: 36, color: AppColors.accent),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No Staff Registered Yet',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.headingCol(context),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'To generate monthly payroll, first add your teachers and staff members with their base salary.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                                ),
                                const SizedBox(height: 20),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    PrimaryButton(
                                      label: 'Quick Add Staff',
                                      icon: Icons.flash_on,
                                      onPressed: _openQuickAddStaffDialog,
                                    ),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.description_outlined, size: 16),
                                      label: const Text('Full Staff Dossier'),
                                      onPressed: _openAddStaffDialog,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }

                        return Container(
                          constraints: const BoxConstraints(maxWidth: 460),
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.borderCol(context)),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.calculate_outlined, size: 48, color: AppColors.accent),
                              const SizedBox(height: 14),
                              Text(
                                'Ready to Generate Payroll for $selectedMonth',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.headingCol(context),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${staffList.length} staff member(s) registered. Click below to compute net salary, allowances, advance recoveries, and payslips.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                              ),
                              const SizedBox(height: 20),
                              PrimaryButton(
                                label: 'Generate Payroll for this Month',
                                icon: Icons.play_arrow,
                                isLoading: _isGeneratingRuns,
                                onPressed: _runMonthlyPayroll,
                              ),
                            ],
                          ),
                        );
                      }(),
                    )
                  : displayedRuns.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.filter_list_off, size: 40, color: AppColors.textMuted),
                              const SizedBox(height: 8),
                              Text('No records matching the "$_payrollFilter" filter.', style: const TextStyle(color: AppColors.textMuted)),
                              const SizedBox(height: 6),
                              TextButton(
                                onPressed: () => setState(() => _payrollFilter = 'all'),
                                child: const Text('Show All Records'),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            color: AppColors.cardBg(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.borderCol(context)),
                          ),
                          child: LayoutBuilder(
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
                                  DataColumn(label: Text('Staff Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Designation', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Base Pay', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Allowances', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Deductions', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Adv. Deducted', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Net Pay', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Payment Date', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                                rows: displayedRuns.map((run) {
                                  return DataRow(
                                    cells: [
                                      DataCell(Text(run.staffName, style: const TextStyle(fontWeight: FontWeight.w600))),
                                      DataCell(Text(run.designation)),
                                      DataCell(Text(run.baseSalary.format())),
                                      DataCell(Text(run.allowances.format())),
                                      DataCell(Text(run.deductions.format())),
                                      // Advance Recovery Highlight Badge
                                      DataCell(
                                        run.advanceRecovery.paisa > 0
                                            ? Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.deepPurple.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(4),
                                                  border: Border.all(color: Colors.deepPurple.shade200),
                                                ),
                                                child: Text(
                                                  '- ${run.advanceRecovery.format()}',
                                                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurple, fontSize: 12),
                                                ),
                                              )
                                            : const Text('-', style: TextStyle(color: AppColors.textMuted)),
                                      ),
                                      DataCell(Text(run.netSalary.format(), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent))),
                                      DataCell(StatusBadge(
                                        label: run.status.toUpperCase(),
                                        type: run.isPaid ? StatusBadgeType.paid : StatusBadgeType.pending,
                                      )),
                                      // Payment Date Column (User Requested: kon c date ko salary mili)
                                      DataCell(
                                        run.isPaid && run.paidAt != null
                                            ? Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.event_available, size: 14, color: Colors.green),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${run.paidAt!.day.toString().padLeft(2, '0')}/${run.paidAt!.month.toString().padLeft(2, '0')}/${run.paidAt!.year}',
                                                    style: TextStyle(fontWeight: FontWeight.w600, color: Colors.green.shade800),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '(${run.paymentMode?.toUpperCase() ?? "CASH"})',
                                                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                                  ),
                                                ],
                                              )
                                            : Text(
                                                'Pending / Unpaid',
                                                style: TextStyle(fontSize: 12, color: Colors.orange.shade800, fontStyle: FontStyle.italic),
                                              ),
                                      ),
                                      // Actions Column (Pay Salary button + Payslip)
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (!run.isPaid) ...[
                                              FilledButton.icon(
                                                icon: const Icon(Icons.payments_outlined, size: 13),
                                                label: const Text('Pay Salary', style: TextStyle(fontSize: 11)),
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: Colors.green.shade700,
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                  minimumSize: const Size(0, 30),
                                                ),
                                                onPressed: () => showDialog<bool>(
                                                  context: context,
                                                  builder: (_) => PayslipDialog(run: run),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            IconButton(
                                              icon: const Icon(Icons.receipt_long, size: 18, color: AppColors.accent),
                                              tooltip: 'View / Print Payslip',
                                              onPressed: () => showDialog<bool>(
                                                context: context,
                                                builder: (_) => PayslipDialog(run: run),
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
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading payroll: $err', style: const TextStyle(color: Colors.red))),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _payrollFilter == value;
    return InkWell(
      onTap: () => setState(() => _payrollFilter = value),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? Colors.white : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Staff Directory
  // ---------------------------------------------------------------------------
  Widget _buildStaffDirectoryTab() {
    final staffAsync = ref.watch(staffListProvider);

    return staffAsync.when(
      data: (staffList) {
        if (staffList.isEmpty) {
          return Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderCol(context)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.people_outline, size: 48, color: AppColors.textMuted),
                  const SizedBox(height: 12),
                  const Text(
                    'No Staff Members Registered Yet',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Add your teachers and administrative staff members here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    children: [
                      PrimaryButton(
                        label: 'Quick Add Staff',
                        icon: Icons.flash_on,
                        onPressed: _openQuickAddStaffDialog,
                      ),
                      OutlinedButton(
                        onPressed: _openAddStaffDialog,
                        child: const Text('Full Dossier'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderCol(context)),
          ),
          child: LayoutBuilder(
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
                            DataColumn(label: Text('Staff Code', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Name', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Phone', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Designation', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('CNIC', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Joined Date', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                          rows: staffList.map((s) {
                            return DataRow(
                              cells: [
                                DataCell(Text(s.staffCode, style: const TextStyle(fontWeight: FontWeight.bold))),
                                DataCell(Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                                DataCell(Text(s.phone)),
                                DataCell(Text(s.designation)),
                                DataCell(Text(s.cnic ?? '-')),
                                DataCell(Text('${s.joiningDate.day}/${s.joiningDate.month}/${s.joiningDate.year}')),
                                DataCell(StatusBadge(
                                  label: s.status.name.toUpperCase(),
                                  type: s.status == StaffStatus.active ? StatusBadgeType.active : StatusBadgeType.inactive,
                                )),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.currency_exchange, size: 18, color: Colors.green),
                                        tooltip: 'Configure Salary & Allowances',
                                        onPressed: () => showDialog<bool>(
                                          context: context,
                                          builder: (_) => SalaryStructureDialog(staff: s),
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.print, size: 18, color: AppColors.accent),
                                        tooltip: 'Print 2-Page Registration Dossier & Agreement',
                                        onPressed: () => _printStaffDossier(s),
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
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading staff: $err', style: const TextStyle(color: Colors.red))),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Salary Advances
  // ---------------------------------------------------------------------------
  Widget _buildAdvancesTab() {
    final advAsync = ref.watch(staffAdvancesListProvider);
    final staffList = ref.watch(staffListProvider).valueOrNull ?? const <StaffMember>[];
    final staffById = {for (final s in staffList) s.id: s};

    return advAsync.when(
      data: (advances) {
        if (advances.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.payments_outlined, size: 48, color: AppColors.textMuted),
                const SizedBox(height: 12),
                const Text('No staff advances issued yet.', style: TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => showDialog<bool>(context: context, builder: (_) => const AdvanceFormDialog()),
                  child: const Text('Issue Salary Advance'),
                ),
              ],
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderCol(context)),
          ),
          child: LayoutBuilder(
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
                            DataColumn(label: Text('Advance ID', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Staff Member', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Issued Amount', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Recovered', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Remaining Balance', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Issue Date', style: TextStyle(fontWeight: FontWeight.bold))),
                            DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                          rows: advances.map((adv) {
                            final staff = staffById[adv.staffId];
                            final staffLabel = staff != null
                                ? '${staff.name} (${staff.designation})'
                                : 'Staff #${adv.staffId}';
                            return DataRow(
                              cells: [
                                DataCell(Text('#ADV-${adv.id.toString().padLeft(4, '0')}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                DataCell(Text(staffLabel)),
                                DataCell(Text(adv.amount.format(), style: const TextStyle(fontWeight: FontWeight.w600))),
                                DataCell(Text(adv.recovered.format(), style: const TextStyle(color: Colors.green))),
                                DataCell(Text(adv.remaining.format(), style: TextStyle(fontWeight: FontWeight.bold, color: adv.remaining.isZero ? Colors.green : Colors.red))),
                                DataCell(Text('${adv.issueDate.day}/${adv.issueDate.month}/${adv.issueDate.year}')),
                                DataCell(StatusBadge(
                                  label: adv.isFullyRecovered ? 'RECOVERED' : 'OUTSTANDING',
                                  type: adv.isFullyRecovered ? StatusBadgeType.paid : StatusBadgeType.pending,
                                )),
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
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading advances: $err', style: const TextStyle(color: Colors.red))),
    );
  }
}
