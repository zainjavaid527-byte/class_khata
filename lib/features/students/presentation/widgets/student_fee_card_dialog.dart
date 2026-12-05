/// Printable Student Fee Card widget.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../core/printing/pdf_document_service.dart';
import '../../../../shared/widgets/pdf_print_preview_dialog.dart';
import '../../../fees/domain/entities/fee_entities.dart';
import '../../../fees/presentation/providers/fee_providers.dart';
import '../../domain/entities/student_entities.dart';

class StudentFeeCardDialog extends ConsumerStatefulWidget {
  const StudentFeeCardDialog({
    super.key,
    required this.student,
    required this.batchName,
    required this.monthlyFee,
    required this.dueDay,
    this.academyName = 'ClassKhata Academy',
  });

  final Student student;
  final String batchName;
  final Money monthlyFee;
  final int dueDay;
  final String academyName;

  @override
  ConsumerState<StudentFeeCardDialog> createState() => _StudentFeeCardDialogState();
}

class _StudentFeeCardDialogState extends ConsumerState<StudentFeeCardDialog> {
  late int _selectedYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final vouchersAsync = ref.watch(studentVouchersProvider(widget.student.id));

    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 10, spreadRadius: 2),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.student.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${widget.student.rollNumber} • ${widget.batchName}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          widget.monthlyFee.format(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'Due: ${widget.dueDay}th of every month',
                          style: const TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Monthly Grid
              Padding(
                padding: const EdgeInsets.all(20),
                child: vouchersAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text('Error loading fee card history: $err', style: const TextStyle(color: AppColors.error)),
                  ),
                  data: (vouchers) {
                    final sortedHistory = [...vouchers]..sort((a, b) => a.monthYear.compareTo(b.monthYear));
                    final years = <int>{
                      DateTime.now().year,
                      for (final v in sortedHistory)
                        if (int.tryParse(v.monthYear.split('-').first) != null)
                          int.parse(v.monthYear.split('-').first),
                    }.toList()
                      ..sort();
                    if (!years.contains(_selectedYear)) {
                      _selectedYear = years.last;
                    }
                    final byMonthKey = <String, FeeVoucher>{};
                    for (final v in sortedHistory) {
                      byMonthKey[v.monthYear] = v;
                    }

                    final totalPaidPaisa = sortedHistory.fold<int>(0, (s, v) => s + v.amountPaid.paisa);
                    final totalDuePaisa = sortedHistory.fold<int>(0, (s, v) => s + v.balanceRemaining.paisa);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'ANNUAL FEE CARD RECORD',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMuted,
                                letterSpacing: 1.1,
                              ),
                            ),
                            DropdownButton<int>(
                              value: _selectedYear,
                              isDense: true,
                              items: years
                                  .map((y) => DropdownMenuItem(value: y, child: Text('Year $y', style: const TextStyle(fontSize: 12))))
                                  .toList(),
                              onChanged: (y) {
                                if (y != null) setState(() => _selectedYear = y);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: List.generate(12, (idx) {
                            final monthNum = (idx + 1).toString().padLeft(2, '0');
                            final key = '$_selectedYear-$monthNum';
                            final voucher = byMonthKey[key];
                            final m = months[idx];

                            Color bgColor = AppColors.inputFill;
                            Color borderColor = AppColors.border;
                            Color statusColor = AppColors.textMuted;
                            String statusLabel = '—';
                            String amountLabel = 'Not billed';

                            if (voucher != null) {
                              if (voucher.isPaidInFull || voucher.status == VoucherStatus.paid) {
                                bgColor = const Color(0xFFECFDF5);
                                borderColor = const Color(0xFF6EE7B7);
                                statusColor = const Color(0xFF047857);
                                statusLabel = 'PAID';
                                amountLabel = voucher.amountPaid.format();
                              } else if (voucher.status == VoucherStatus.partial) {
                                bgColor = const Color(0xFFFFFBEB);
                                borderColor = const Color(0xFFFCD34D);
                                statusColor = const Color(0xFFB45309);
                                statusLabel = 'PARTIAL';
                                amountLabel = 'Due: ${voucher.balanceRemaining.format()}';
                              } else if (voucher.status == VoucherStatus.overdue || DateTime.now().isAfter(voucher.dueDate)) {
                                bgColor = const Color(0xFFFEF2F2);
                                borderColor = const Color(0xFFFCA5A5);
                                statusColor = const Color(0xFFB91C1C);
                                statusLabel = 'OVERDUE';
                                amountLabel = 'Due: ${voucher.balanceRemaining.format()}';
                              } else {
                                bgColor = const Color(0xFFEFF6FF);
                                borderColor = const Color(0xFF93C5FD);
                                statusColor = const Color(0xFF1D4ED8);
                                statusLabel = 'DUE';
                                amountLabel = voucher.balanceRemaining.format();
                              }
                            }

                            return Container(
                              width: 132,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                border: Border.all(color: borderColor),
                                borderRadius: BorderRadius.circular(6),
                                color: bgColor,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        m,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                          color: AppColors.heading,
                                        ),
                                      ),
                                      Text(
                                        statusLabel,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    amountLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: voucher != null ? FontWeight.w600 : FontWeight.normal,
                                      color: voucher != null ? AppColors.heading : AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Lifetime Paid: ${Money(totalPaidPaisa).format()}  •  Outstanding Balance: ${Money(totalDuePaisa).format()}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.heading),
                        ),
                      ],
                    );
                  },
                ),
              ),
              // Footer
              Padding(
                padding: const EdgeInsets.only(bottom: 16, right: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.print, size: 16),
                      label: const Text('Print Preview'),
                      onPressed: () {
                        final history = [...(vouchersAsync.valueOrNull ?? <FeeVoucher>[])]
                          ..sort((a, b) => a.monthYear.compareTo(b.monthYear));
                        PdfPrintPreviewDialog.show(
                          context,
                          title: 'Fee Ledger Card - ${widget.student.name}',
                          pdfFileName: 'fee_card_${widget.student.rollNumber}.pdf',
                          buildPdf: (format) => PdfDocumentService.generateStudentFeeCardPdf(
                            student: widget.student,
                            batchName: widget.batchName,
                            academyName: widget.academyName,
                            history: history,
                            format: format,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
