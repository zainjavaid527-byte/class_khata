/// Professional Purchase Invoice / Bill Dialog.
/// Displays purchased items breakdown, costs, quantities, supplier info, and balance payable.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/printing/pdf_document_service.dart';
import '../../../../shared/widgets/pdf_print_preview_dialog.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import 'supplier_dialog.dart';

class PurchaseReceiptDialog extends ConsumerWidget {
  const PurchaseReceiptDialog({
    super.key,
    required this.purchase,
    this.items,
  });

  final PurchaseRecord purchase;
  final List<PurchaseLineItem>? items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(purchase.purchaseDate);

    final resolvedItems = items ??
        (ref.watch(purchaseItemsProvider(purchase.id)).asData?.value ?? purchase.items);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 750),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.shopping_bag_outlined, color: AppColors.accent, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Purchase Bill Details',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.headingCol(context),
                            ),
                          ),
                          Text(
                            purchase.purchaseNumber,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Content Area
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Supplier & Bill Meta Card
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E232A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? const Color(0xFF333B44) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'SUPPLIER',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        purchase.supplierName,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.headingCol(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: purchase.isFullPaid
                                        ? AppColors.success.withValues(alpha: 0.15)
                                        : (purchase.isFullUdhar
                                            ? AppColors.error.withValues(alpha: 0.15)
                                            : AppColors.warning.withValues(alpha: 0.15)),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    purchase.isFullPaid
                                        ? 'PAID'
                                        : (purchase.isFullUdhar ? 'FULL UDHAAR' : 'PARTIAL UDHAAR'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: purchase.isFullPaid
                                          ? AppColors.success
                                          : (purchase.isFullUdhar ? AppColors.error : AppColors.warning),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _metaItem(
                                  context: context,
                                  label: 'Date & Time',
                                  value: dateStr,
                                ),
                                _metaItem(
                                  context: context,
                                  label: 'Invoice / Bilty #',
                                  value: (purchase.invoiceNumber != null && purchase.invoiceNumber!.isNotEmpty)
                                      ? purchase.invoiceNumber!
                                      : 'N/A',
                                ),
                                _metaItem(
                                  context: context,
                                  label: 'Payment Method',
                                  value: purchase.paymentMode.toUpperCase(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Items Purchased Table Header
                      Text(
                        'PURCHASED ITEMS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Purchased Items List
                      if (resolvedItems.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border.all(color: isDark ? const Color(0xFF333B44) : const Color(0xFFE2E8F0)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('Loading purchased items details...'),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: isDark ? const Color(0xFF333B44) : const Color(0xFFE2E8F0),
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF262C36) : const Color(0xFFF1F5F9),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                                ),
                                child: const Row(
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: Text(
                                        'Item Description',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        'Qty',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Unit Cost',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Total',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: resolvedItems.length,
                                separatorBuilder: (_, __) => Divider(
                                  height: 1,
                                  color: isDark ? const Color(0xFF2D3540) : const Color(0xFFF1F5F9),
                                ),
                                itemBuilder: (ctx, idx) {
                                  final item = resolvedItems[idx];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          flex: 5,
                                          child: Text(
                                            item.itemName,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            '${item.quantity}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            item.unitCost.format(),
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(fontSize: 13),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            item.totalCost.format(),
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),

                      // Financial Summary Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E232A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? const Color(0xFF333B44) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Column(
                          children: [
                            _summaryRow('Total Bill Amount', purchase.totalAmount.format()),
                            const SizedBox(height: 6),
                            _summaryRow('Amount Paid at Purchase', purchase.paidAmount.format()),
                            const Divider(height: 16),
                            _summaryRow(
                              'Supplier Udhaar / Balance Due',
                              purchase.balanceDue.format(),
                              isBold: true,
                              color: purchase.balanceDue.paisa > 0 ? AppColors.error : AppColors.success,
                            ),
                          ],
                        ),
                      ),

                      if (purchase.notes != null && purchase.notes!.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            'Notes: ${purchase.notes}',
                            style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const Divider(height: 24),

              // Bottom Actions
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy Summary'),
                    onPressed: () async {
                      final effectiveItems = resolvedItems.isNotEmpty
                          ? resolvedItems
                          : await ref.read(purchaseItemsProvider(purchase.id).future);
                      final buf = StringBuffer()
                        ..writeln('PURCHASE BILL: ${purchase.purchaseNumber}')
                        ..writeln('Supplier: ${purchase.supplierName}')
                        ..writeln('Date: $dateStr')
                        ..writeln('Payment Mode: ${purchase.paymentMode.toUpperCase()}');
                      if (purchase.invoiceNumber != null && purchase.invoiceNumber!.isNotEmpty) {
                        buf.writeln('Invoice #: ${purchase.invoiceNumber}');
                      }
                      buf.writeln('------------------------------');
                      for (final it in effectiveItems) {
                        buf.writeln(
                            '${it.itemName} x${it.quantity} @ ${it.unitCost.format()} = ${it.totalCost.format()}');
                      }
                      buf
                        ..writeln('------------------------------')
                        ..writeln('Total: ${purchase.totalAmount.format()}')
                        ..writeln('Paid: ${purchase.paidAmount.format()}')
                        ..writeln('Balance Due: ${purchase.balanceDue.format()}');
                      await Clipboard.setData(ClipboardData(text: buf.toString()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Purchase summary copied to clipboard!')),
                        );
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.print, size: 16),
                    label: const Text('Print Bill PDF'),
                    onPressed: () async {
                      final effectiveItems = resolvedItems.isNotEmpty
                          ? resolvedItems
                          : await ref.read(purchaseItemsProvider(purchase.id).future);
                      final academy = ref.read(academyProfileProvider).valueOrNull;
                      if (!context.mounted) return;
                      PdfPrintPreviewDialog.show(
                        context,
                        title: 'Purchase Bill - ${purchase.purchaseNumber}',
                        pdfFileName: 'Purchase-${purchase.purchaseNumber}.pdf',
                        buildPdf: (format) => PdfDocumentService.generatePurchaseBillPdf(
                          purchase: purchase,
                          items: effectiveItems,
                          academyName: academy?.name ?? 'Academy Store',
                          academyPhone: academy?.phone,
                          academyAddress: academy?.address,
                          format: format,
                        ),
                      );
                    },
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  if (purchase.balanceDue.paisa > 0)
                    PrimaryButton(
                      label: 'Pay Supplier Balance',
                      icon: Icons.payments_outlined,
                      onPressed: () async {
                        final paid = await showDialog<bool>(
                          context: context,
                          builder: (_) => SupplierPaymentDialog(
                            preselectedSupplierId: purchase.supplierId,
                          ),
                        );
                        if ((paid ?? false) && context.mounted) {
                          ref.invalidate(purchasesProvider);
                          ref.invalidate(suppliersProvider);
                          ref.invalidate(supplierLedgerProvider(purchase.supplierId));
                          Navigator.of(context).pop();
                        }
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

  Widget _metaItem({
    required BuildContext context,
    required String label,
    required String value,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.headingCol(context),
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 14 : 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 15 : 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
