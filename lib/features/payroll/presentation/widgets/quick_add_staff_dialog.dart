/// Quick Add Staff Member Dialog (Fast 1-screen staff addition).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/payroll_providers.dart';

class QuickAddStaffDialog extends ConsumerStatefulWidget {
  const QuickAddStaffDialog({super.key});

  @override
  ConsumerState<QuickAddStaffDialog> createState() => _QuickAddStaffDialogState();
}

class _QuickAddStaffDialogState extends ConsumerState<QuickAddStaffDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _designationCtrl = TextEditingController(text: 'Senior Teacher');
  final _cnicCtrl = TextEditingController();
  final _baseSalaryCtrl = TextEditingController(text: '35000');
  final _allowancesCtrl = TextEditingController(text: '0');

  String _structureType = 'fixed_monthly';
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _designationCtrl.dispose();
    _cnicCtrl.dispose();
    _baseSalaryCtrl.dispose();
    _allowancesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final designation = _designationCtrl.text.trim();

    if (name.isEmpty || phone.isEmpty || designation.isEmpty) {
      setState(() => _errorMessage = 'Full Name, Phone number, and Designation are required.');
      return;
    }

    final baseRupees = double.tryParse(_baseSalaryCtrl.text.trim()) ?? 0;
    final allowRupees = double.tryParse(_allowancesCtrl.text.trim()) ?? 0;

    if (baseRupees <= 0) {
      setState(() => _errorMessage = 'Base salary must be greater than zero.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userId = currentUser?.id ?? 2;

    final createStaffUseCase = ref.read(createStaffMemberUseCaseProvider);
    final repo = ref.read(payrollRepositoryProvider);

    final staffRes = await createStaffUseCase(
      name: name,
      phone: phone,
      designation: designation,
      cnic: _cnicCtrl.text.trim().isEmpty ? null : _cnicCtrl.text.trim(),
      createdBy: userId,
    );

    if (!mounted) return;

    if (staffRes.isFailure) {
      setState(() {
        _isLoading = false;
        _errorMessage = staffRes.fold(onSuccess: (_) => '', onFailure: (f) => f.message);
      });
      return;
    }

    final newStaff = staffRes.fold(onSuccess: (s) => s, onFailure: (_) => throw Exception());

    // Assign salary structure
    final structRes = await repo.setSalaryStructure(
      staffId: newStaff.id,
      structureType: _structureType,
      baseAmount: Money.fromRupees(baseRupees),
      allowances: Money.fromRupees(allowRupees),
      deductions: const Money(0),
      createdBy: userId,
    );

    if (!mounted) return;

    structRes.fold(
      onSuccess: (_) {
        ref.invalidate(staffListProvider);
        ref.invalidate(payrollRunsListProvider);
        Navigator.of(context).pop(newStaff);
      },
      onFailure: (f) => setState(() {
        _isLoading = false;
        _errorMessage = 'Staff created but salary structure failed: ${f.message}';
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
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
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.accentLight.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.person_add_alt_1, color: AppColors.accent, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quick Add Staff Member',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.headingCol(context),
                            ),
                          ),
                          const Text(
                            'Add staff & configure base salary in one step',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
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
              const SizedBox(height: 16),

              if (_errorMessage != null) ...[
                ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 12),
              ],

              AppTextField(
                controller: _nameCtrl,
                label: 'Full Name *',
                hint: 'e.g. Sir Muhammad Usman, Miss Ayesha Khan',
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _phoneCtrl,
                      label: 'Phone Number *',
                      hint: '0300-1234567',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      controller: _cnicCtrl,
                      label: 'CNIC (Optional)',
                      hint: '35202-xxxxxxx-x',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: AppTextField(
                      controller: _designationCtrl,
                      label: 'Designation / Role *',
                      hint: 'e.g. Senior Teacher, Science Teacher',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      value: _structureType,
                      decoration: const InputDecoration(
                        labelText: 'Pay Type',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'fixed_monthly', child: Text('Monthly Fixed')),
                        DropdownMenuItem(value: 'per_period', child: Text('Per Period')),
                        DropdownMenuItem(value: 'hourly', child: Text('Hourly')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _structureType = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _baseSalaryCtrl,
                      label: 'Base Salary (PKR) *',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      controller: _allowancesCtrl,
                      label: 'Monthly Allowances (PKR)',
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
                    label: 'Save Staff Member',
                    icon: Icons.check,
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
