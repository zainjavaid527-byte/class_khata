/// Edit Salary Structure Dialog (Update Base Salary & Allowances).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/payroll_entities.dart';
import '../providers/payroll_providers.dart';

class SalaryStructureDialog extends ConsumerStatefulWidget {
  const SalaryStructureDialog({super.key, required this.staff});

  final StaffMember staff;

  @override
  ConsumerState<SalaryStructureDialog> createState() => _SalaryStructureDialogState();
}

class _SalaryStructureDialogState extends ConsumerState<SalaryStructureDialog> {
  final _baseAmountCtrl = TextEditingController();
  final _allowancesCtrl = TextEditingController(text: '0');
  final _deductionsCtrl = TextEditingController(text: '0');
  String _structureType = 'fixed';
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  static String _normalizeStructureType(String raw) {
    return switch (raw) {
      'fixed' || 'fixed_monthly' => 'fixed',
      'per_class' || 'per_period' => 'per_class',
      'per_hour' || 'hourly' => 'per_hour',
      _ => 'fixed',
    };
  }

  static String _formatRupeesInput(Money amount) {
    return amount.paisa % 100 == 0
        ? (amount.paisa ~/ 100).toString()
        : (amount.paisa / 100).toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    _loadExistingStructure();
  }

  Future<void> _loadExistingStructure() async {
    setState(() => _isLoading = true);
    try {
      final struct = await ref.read(staffSalaryStructureProvider(widget.staff.id).future);
      if (struct != null && mounted) {
        _baseAmountCtrl.text = _formatRupeesInput(struct.baseAmount);
        _allowancesCtrl.text = _formatRupeesInput(struct.allowances);
        _deductionsCtrl.text = _formatRupeesInput(struct.deductions);
        _structureType = _normalizeStructureType(struct.structureType);
      } else {
        _baseAmountCtrl.text = '35000';
      }
    } catch (e) {
      if (mounted) _errorMessage = 'Could not load existing salary structure: $e';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _baseAmountCtrl.dispose();
    _allowancesCtrl.dispose();
    _deductionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final baseRupees = double.tryParse(_baseAmountCtrl.text.trim()) ?? 0;
    final allowRupees = double.tryParse(_allowancesCtrl.text.trim()) ?? 0;
    final dedRupees = double.tryParse(_deductionsCtrl.text.trim()) ?? 0;

    if (baseRupees <= 0) {
      setState(() => _errorMessage = 'Base pay must be greater than zero.');
      return;
    }
    if (allowRupees < 0 || dedRupees < 0) {
      setState(() => _errorMessage = 'Allowances and deductions cannot be negative.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userId = currentUser?.id ?? 2;
    final repo = ref.read(payrollRepositoryProvider);

    final res = await repo.setSalaryStructure(
      staffId: widget.staff.id,
      structureType: _structureType,
      baseAmount: Money.fromRupees(baseRupees),
      allowances: Money.fromRupees(allowRupees),
      deductions: Money.fromRupees(dedRupees),
      createdBy: userId,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        ref.invalidate(staffSalaryStructureProvider(widget.staff.id));
        ref.invalidate(payrollRunsListProvider);
        Navigator.of(context).pop(true);
      },
      onFailure: (f) => setState(() {
        _isSaving = false;
        _errorMessage = f.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.attach_money, color: AppColors.accent, size: 24),
                      const SizedBox(width: 8),
                      Text(
                        'Salary Structure',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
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
              const SizedBox(height: 4),
              Text(
                'Staff: ${widget.staff.name} (${widget.staff.designation})',
                style: const TextStyle(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),

              if (_errorMessage != null) ...[
                ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 12),
              ],

              if (_isLoading)
                const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
              else ...[
                DropdownButtonFormField<String>(
                  value: _structureType,
                  decoration: const InputDecoration(
                    labelText: 'Salary Structure Type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'fixed', child: Text('Fixed Monthly Salary')),
                    DropdownMenuItem(value: 'per_class', child: Text('Per Class / Lecture Basis')),
                    DropdownMenuItem(value: 'per_hour', child: Text('Hourly Rate')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _structureType = val);
                  },
                ),
                const SizedBox(height: 12),

                AppTextField(
                  controller: _baseAmountCtrl,
                  label: 'Base Pay (PKR) *',
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _allowancesCtrl,
                        label: 'Allowances (PKR)',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        controller: _deductionsCtrl,
                        label: 'Deductions (PKR)',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    PrimaryButton(
                      label: 'Save Structure',
                      icon: Icons.check,
                      isLoading: _isSaving,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
