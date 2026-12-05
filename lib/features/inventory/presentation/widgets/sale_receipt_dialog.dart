/// Professional Sale Receipt / POS Invoice Dialog.
/// Allows viewing, printing 80mm thermal receipt or A4 invoice, and copying summary.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/printing/pdf_document_service.dart';
import '../../../../shared/widgets/pdf_print_preview_dialog.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';

class SaleReceiptDialog extends ConsumerWidget {
  const SaleReceiptDialog({
    super.key,
    required this.sale,
    this.items,
  });

  final SaleRecord sale;
  final List<SaleLineItem>? items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final academyAsync = ref.watch(academyProfileProvider);
    final academy = academyAsync.asData?.value;
    final academyName = academy?.name ?? 'Academy Store';
    final academyAddress = academy?.address;
    final academyPhone = academy?.phone;

    final resolvedItems = items ?? (ref.watch(saleItemsProvider(sale.id)).asData?.value ?? sale.items);

    final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(sale.saleDate);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.receipt_long, color: AppColors.accent, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Sale Receipt',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.headingCol(context),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 16),

              // Scrollable Thermal Receipt Card
              Expanded(
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E232A) : const Color(0xFFFBFBFB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark ? const Color(0xFF333B44) : const Color(0xFFE2E8F0),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Store / Academy Header
                        Center(
                          child: Text(
                            academyName,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (academyAddress != null && academyAddress.isNotEmpty)
                          Center(
                            child: Text(
                              academyAddress,
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        if (academyPhone != null && academyPhone.isNotEmpty)
                          Center(
                            child: Text(
                              'Phone: $academyPhone',
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        const SizedBox(height: 8),
                        _dottedLine(),
                        const SizedBox(height: 6),

                        // Title & Invoice Number
                        const Center(
                          child: Text(
                            'CASH MEMO / POS INVOICE',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _dottedLine(),
                        const SizedBox(height: 8),

                        _metaRow('Invoice No:', sale.saleNumber, isBold: true),
                        _metaRow('Date & Time:', dateStr),
                        _metaRow('Customer:', sale.customerName),
                        _metaRow('Type:', sale.customerType.toUpperCase()),
                        _metaRow('Payment Mode:', sale.paymentMode.toUpperCase()),
                        if (sale.customerPhone != null && sale.customerPhone!.isNotEmpty)
                          _metaRow('Phone:', sale.customerPhone!),

                        const SizedBox(height: 10),
                        _dottedLine(),
                        const SizedBox(height: 6),

                        // Line items header
                        const Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Text('Item', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text('Qty', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text('Rate', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text('Total', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _dottedLine(),
                        const SizedBox(height: 6),

                        // Line items rows
                        if (resolvedItems.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Center(
                              child: Text('No item details available', style: TextStyle(fontSize: 11, color: Colors.grey)),
                            ),
                          )
                        else
                          ...resolvedItems.map((it) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: Text(
                                      it.itemName,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      '${it.quantity}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      it.unitPrice.format(),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      it.totalAmount.format(),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),

                        const SizedBox(height: 8),
                        _dottedLine(),
                        const SizedBox(height: 8),

                        // Totals section
                        _metaRow('Subtotal:', sale.totalAmount.format()),
                        if (sale.discountAmount.paisa > 0)
                          _metaRow('Discount:', '- ${sale.discountAmount.format()}', color: Colors.red.shade700),
                        const SizedBox(height: 4),
                        const Divider(height: 1),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('NET PAYABLE:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                            Text(
                              sale.netAmount.format(),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.accent),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _metaRow('Paid Amount:', sale.paidAmount.format()),
                        if (sale.dueAmount.paisa > 0)
                          _metaRow('UDHAAR / BALANCE DUE:', sale.dueAmount.format(), isBold: true, color: Colors.red.shade800),
                        if (sale.changeAmount.paisa > 0)
                          _metaRow('Change Due:', sale.changeAmount.format(), isBold: true, color: Colors.green.shade700),

                        if (sale.notes != null && sale.notes!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('Note: ${sale.notes}', style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
                        ],

                        const SizedBox(height: 14),
                        _dottedLine(),
                        const SizedBox(height: 8),

                        // Footer
                        const Center(
                          child: Text(
                            'Thank you for your visit!',
                            style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.textMuted),
                          ),
                        ),
                        const Center(
                          child: Text(
                            'ClassKhata Desktop System',
                            style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Bottom Action Buttons
              Row(
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy Text'),
                    onPressed: () async {
                      final effectiveItems = resolvedItems.isNotEmpty
                          ? resolvedItems
                          : await ref.read(saleItemsProvider(sale.id).future);
                      final buffer = StringBuffer();
                      buffer.writeln('==============================');
                      buffer.writeln(academyName);
                      buffer.writeln('POS SALE INVOICE: ${sale.saleNumber}');
                      buffer.writeln('Date: $dateStr');
                      buffer.writeln('Customer: ${sale.customerName} (${sale.customerType})');
                      buffer.writeln('Payment: ${sale.paymentMode.toUpperCase()}');
                      buffer.writeln('------------------------------');
                      for (final it in effectiveItems) {
                        buffer.writeln('${it.itemName} x${it.quantity} @ ${it.unitPrice.format()} = ${it.totalAmount.format()}');
                      }
                      buffer.writeln('------------------------------');
                      buffer.writeln('Subtotal: ${sale.totalAmount.format()}');
                      if (sale.discountAmount.paisa > 0) {
                        buffer.writeln('Discount: -${sale.discountAmount.format()}');
                      }
                      buffer.writeln('NET TOTAL: ${sale.netAmount.format()}');
                      buffer.writeln('Paid: ${sale.paidAmount.format()}');
                      if (sale.changeAmount.paisa > 0) {
                        buffer.writeln('Change: ${sale.changeAmount.format()}');
                      }
                      buffer.writeln('==============================');
                      await Clipboard.setData(ClipboardData(text: buffer.toString()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Receipt copied to clipboard!')),
                        );
                      }
                    },
                  ),
                  const Spacer(),
                  PrimaryButton(
                    label: 'Print Thermal / A4',
                    icon: Icons.print,
                    onPressed: () async {
                      final effectiveItems = resolvedItems.isNotEmpty
                          ? resolvedItems
                          : await ref.read(saleItemsProvider(sale.id).future);
                      if (!context.mounted) return;
                      PdfPrintPreviewDialog.show(
                        context,
                        title: 'POS Receipt - ${sale.saleNumber}',
                        initialFormat: PdfPageFormat.roll80,
                        pdfFileName: 'Sale-${sale.saleNumber}.pdf',
                        buildPdf: (format) => PdfDocumentService.generateSaleReceiptPdf(
                          sale: sale,
                          items: effectiveItems,
                          academyName: academyName,
                          academyAddress: academyAddress,
                          academyPhone: academyPhone,
                          format: format,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dottedLine() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 6).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => const SizedBox(
              width: 3,
              height: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: Colors.grey)),
            ),
          ),
        );
      },
    );
  }
}
