/// Dialog to receive and record customer udhaar (credit) payments.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/payment_modes.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';

class UdharPaymentDialog extends ConsumerStatefulWidget {
  const UdharPaymentDialog({super.key, required this.sale});

  final SaleRecord sale;

  @override
  ConsumerState<UdharPaymentDialog> createState() => _UdharPaymentDialogState();
}

class _UdharPaymentDialogState extends ConsumerState<UdharPaymentDialog> {
  late final TextEditingController _amountCtrl;
  final _notesCtrl = TextEditingController();
  String _paymentMode = PaymentModes.handCash;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final remainingDueRupees = widget.sale.dueAmount.paisa / 100.0;
    _amountCtrl = TextEditingController(
      text: remainingDueRupees.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final enteredAmount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (enteredAmount <= 0) {
      setState(() => _errorMessage = 'Please enter a valid payment amount greater than 0.');
      return;
    }

    final maxDueRupees = widget.sale.dueAmount.paisa / 100.0;
    if (enteredAmount > maxDueRupees) {
      setState(() => _errorMessage = 'Payment cannot exceed remaining due amount (${widget.sale.dueAmount.format()}).');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final useCase = ref.read(recordCustomerUdharPaymentUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      saleId: widget.sale.id,
      amount: Money.fromRupees(enteredAmount),
      paymentMode: _paymentMode,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdBy: createdBy,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (updatedSale) {
        ref.invalidate(salesProvider);
        ref.invalidate(dashboardProfitLossProvider);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Udhaar payment of ${Money.fromRupees(enteredAmount).format()} received from "${widget.sale.customerName}"! Khata updated.',
            ),
            backgroundColor: Colors.green.shade800,
          ),
        );
        Navigator.of(context).pop(true);
      },
      onFailure: (f) {
        setState(() {
          _isLoading = false;
          _errorMessage = f.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade700,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.payments_outlined, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Receive Udhaar Payment',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.headingCol(context),
                            ),
                          ),
                          Text(
                            'Invoice ${widget.sale.saleNumber}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const Divider(height: 20),

              if (_errorMessage != null) ...[
                ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 12),
              ],

              // Customer Info Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Customer Name:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        Text(widget.sale.customerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                    if (widget.sale.customerPhone != null && widget.sale.customerPhone!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Phone / Mobile:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                          Text(widget.sale.customerPhone!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        ],
                      ),
                    ],
                    const Divider(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Bill:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        Text(widget.sale.netAmount.format(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Already Paid:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                        Text(widget.sale.paidAmount.format(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.green)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Remaining Due Banner
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade400, width: 1.2),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'OUTSTANDING UDHAAR:',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Colors.red),
                    ),
                    Text(
                      widget.sale.dueAmount.format(),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.red.shade900),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Payment Received Input
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                decoration: const InputDecoration(
                  labelText: 'Payment Amount Received (PKR) *',
                  hintText: 'Enter amount paid by customer',
                  prefixText: 'Rs ',
                  prefixStyle: TextStyle(fontWeight: FontWeight.bold),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),

              // Quick amount presets
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () {
                      final due = widget.sale.dueAmount.paisa / 100.0;
                      _amountCtrl.text = due.toStringAsFixed(0);
                    },
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                    child: const Text('Pay Full Due', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () {
                      final half = (widget.sale.dueAmount.paisa / 200.0).round();
                      _amountCtrl.text = half.toString();
                    },
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                    child: const Text('Pay Half (50%)', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Payment Mode
              DropdownButtonFormField<String>(
                value: _paymentMode,
                decoration: const InputDecoration(
                  labelText: 'Payment Mode',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                items: const [
                  DropdownMenuItem(value: PaymentModes.handCash, child: Text('💵 Hand Cash')),
                  DropdownMenuItem(value: PaymentModes.bank, child: Text('🏦 Bank Transfer')),
                  DropdownMenuItem(value: PaymentModes.jazzCash, child: Text('📱 JazzCash')),
                  DropdownMenuItem(value: PaymentModes.easyPaisa, child: Text('📱 EasyPaisa')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _paymentMode = val);
                },
              ),
              const SizedBox(height: 12),

              // Notes
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Receipt Notes (Optional)',
                  hintText: 'e.g. Paid at store counter by brother',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 18),

              // Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    label: 'Record Payment & Clear Khata',
                    icon: Icons.check_circle_outline,
                    isLoading: _isLoading,
                    onPressed: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
