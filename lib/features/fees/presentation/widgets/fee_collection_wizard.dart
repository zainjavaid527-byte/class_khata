/// 3-Step Fee Collection Wizard (Single Student & Family / Siblings Mode):
///   Step 1: Search student or family & pick open voucher(s)
///   Step 2: Enter collection amount & payment mode (FIFO allocation across siblings)
///   Step 3: Confirm and print receipt(s) / open WhatsApp link
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/payment_modes.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../academics/presentation/providers/academic_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../finance/presentation/providers/finance_providers.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../../students/domain/entities/student_entities.dart';
import '../../../students/presentation/providers/student_providers.dart';
import '../../domain/entities/fee_entities.dart';
import '../providers/fee_providers.dart';
import 'receipt_dialog.dart';

typedef _AllocatedBill = ({Student student, FeeVoucher voucher, Money allocated});
typedef _FamilyReceiptRecord = ({
  Student student,
  Payment payment,
  Receipt receipt,
  FeeVoucher updatedVoucher,
});

class FeeCollectionWizard extends ConsumerStatefulWidget {
  const FeeCollectionWizard({super.key, this.initialStudent});

  final Student? initialStudent;

  @override
  ConsumerState<FeeCollectionWizard> createState() => _FeeCollectionWizardState();
}

class _FeeCollectionWizardState extends ConsumerState<FeeCollectionWizard> {
  int _currentStep = 0;
  bool _isLoading = false;
  String? _errorMessage;

  // Collection mode
  bool _isFamilyMode = false;

  // Step 1: Single Student selections
  Student? _selectedStudent;
  FeeVoucher? _selectedVoucher;

  // Step 1: Family selections
  Family? _selectedFamily;
  List<({Student student, FeeVoucher voucher})> _familyOpenBills = const [];

  final _searchCtrl = TextEditingController();

  // Step 2: Payment inputs
  final _amountCtrl = TextEditingController();
  String _paymentMode = PaymentModes.handCash;
  final _refCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialStudent != null) {
      _selectedStudent = widget.initialStudent;
      _searchCtrl.text = widget.initialStudent!.name;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final openVouchers = ref.read(allOpenVouchersProvider).valueOrNull ?? const <FeeVoucher>[];
        final studentBills = openVouchers
            .where((v) => v.studentId == widget.initialStudent!.id && !v.isPaidInFull && v.status != VoucherStatus.cancelled)
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
        if (studentBills.isNotEmpty) {
          setState(() {
            _selectedVoucher = studentBills.first;
            _amountCtrl.text = _selectedVoucher!.balanceRemaining.inRupees.toStringAsFixed(0);
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _amountCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Money get _maxPayable {
    if (!_isFamilyMode) {
      return _selectedVoucher?.balanceRemaining ?? const Money.zero();
    }
    final totalPaisa = _familyOpenBills.fold<int>(0, (sum, b) => sum + b.voucher.balanceRemaining.paisa);
    return Money(totalPaisa);
  }

  List<_AllocatedBill> _computeFamilyAllocations(Money totalPayment) {
    var remainingPaisa = totalPayment.paisa;
    final allocations = <_AllocatedBill>[];
    for (final bill in _familyOpenBills) {
      if (remainingPaisa <= 0) break;
      final duePaisa = bill.voucher.balanceRemaining.paisa;
      if (duePaisa <= 0) continue;
      final payPaisa = remainingPaisa < duePaisa ? remainingPaisa : duePaisa;
      allocations.add((
        student: bill.student,
        voucher: bill.voucher,
        allocated: Money(payPaisa),
      ));
      remainingPaisa -= payPaisa;
    }
    return allocations;
  }

  bool get _requiresReference =>
      _paymentMode != PaymentModes.handCash && _paymentMode != 'cash';

  String? _validateStep2Inputs() {
    final enteredRupees = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (enteredRupees <= 0) {
      return 'Payment amount must be greater than zero.';
    }
    final enteredMoney = Money.fromRupees(enteredRupees);
    if (enteredMoney > _maxPayable) {
      return 'Entered amount (${enteredMoney.format()}) exceeds open balance (${_maxPayable.format()}).';
    }
    if (_requiresReference && _refCtrl.text.trim().isEmpty) {
      return 'Transaction Reference / TID / Cheque # is required for ${_paymentMode.replaceAll('_', ' ')}.';
    }
    return null;
  }

  Future<void> _submitCollection() async {
    final validationErr = _validateStep2Inputs();
    if (validationErr != null) {
      setState(() => _errorMessage = validationErr);
      return;
    }

    if (!_isFamilyMode && (_selectedVoucher == null || _selectedStudent == null)) return;
    if (_isFamilyMode && (_selectedFamily == null || _familyOpenBills.isEmpty)) return;

    final enteredMoney = Money.fromRupees(double.parse(_amountCtrl.text.trim()));
    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? const <Permission>{};
    final useCase = ref.read(collectFeeUseCaseProvider);
    final refNum = _refCtrl.text.trim().isEmpty ? null : _refCtrl.text.trim();
    final createdBy = currentUser?.id ?? 1;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    if (!_isFamilyMode) {
      final result = await useCase(
        userPermissions: userPermissions,
        voucherId: _selectedVoucher!.id,
        studentId: _selectedStudent!.id,
        amount: enteredMoney,
        paymentMode: _paymentMode,
        referenceNumber: refNum,
        createdBy: createdBy,
      );

      if (!mounted) return;

      result.fold(
        onSuccess: (data) {
          _invalidateFeeCaches([_selectedStudent!.id]);
          Navigator.of(context).pop();

          final academy = ref.read(academyProfileProvider).valueOrNull;
          final academicData = ref.read(academicDataProvider).valueOrNull;
          final batchName = academicData?.batches
              .where((b) => b.id == _selectedVoucher!.batchId)
              .firstOrNull
              ?.name;
          final families = ref.read(familiesListProvider).valueOrNull ?? const <Family>[];
          final guardianName = _selectedStudent!.familyId != null
              ? families.where((f) => f.id == _selectedStudent!.familyId).firstOrNull?.guardianName
              : null;

          showDialog(
            context: context,
            builder: (_) => ReceiptDialog(
              receipt: data.receipt,
              studentName: _selectedStudent!.name,
              guardianName: guardianName,
              guardianPhone: _selectedStudent!.guardianPhone,
              voucherNumber: _selectedVoucher!.voucherNumber,
              paymentMode: data.payment.paymentMode,
              rollNumber: _selectedStudent!.rollNumber,
              academyName: academy?.name ?? 'ClassKhata Academy',
              academyPhone: academy?.phone,
              academyAddress: academy?.address,
              voucher: data.updatedVoucher,
              batchName: batchName,
            ),
          );
        },
        onFailure: (f) => setState(() {
          _isLoading = false;
          _errorMessage = f.message;
        }),
      );
      return;
    }

    // Family Collection Mode: allocate lump-sum FIFO across siblings' open vouchers
    final allocations = _computeFamilyAllocations(enteredMoney);
    if (allocations.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No open vouchers available to allocate this payment.';
      });
      return;
    }

    final collectedRecords = <_FamilyReceiptRecord>[];
    String? failureMessage;
    for (final slice in allocations) {
      final res = await useCase(
        userPermissions: userPermissions,
        voucherId: slice.voucher.id,
        studentId: slice.student.id,
        amount: slice.allocated,
        paymentMode: _paymentMode,
        referenceNumber: refNum,
        createdBy: createdBy,
      );
      res.fold(
        onSuccess: (data) {
          collectedRecords.add((
            student: slice.student,
            payment: data.payment,
            receipt: data.receipt,
            updatedVoucher: data.updatedVoucher,
          ));
        },
        onFailure: (f) => failureMessage = f.message,
      );
      if (failureMessage != null) break;
    }

    if (!mounted) return;

    if (collectedRecords.isNotEmpty) {
      _invalidateFeeCaches(collectedRecords.map((r) => r.student.id));
    }

    if (failureMessage != null && collectedRecords.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = failureMessage;
      });
      return;
    }

    final family = _selectedFamily!;
    final academy = ref.read(academyProfileProvider).valueOrNull;
    final academicData = ref.read(academicDataProvider).valueOrNull;
    final batchNamesById = <int, String>{
      if (academicData != null)
        for (final b in academicData.batches) b.id: b.name,
    };

    Navigator.of(context).pop();
    showDialog(
      context: context,
      builder: (_) => _FamilyReceiptsDialog(
        family: family,
        records: collectedRecords,
        partialError: failureMessage,
        academyName: academy?.name ?? 'ClassKhata Academy',
        academyPhone: academy?.phone,
        academyAddress: academy?.address,
        batchNamesById: batchNamesById,
      ),
    );
  }

  void _invalidateFeeCaches(Iterable<int> studentIds) {
    ref.invalidate(vouchersListProvider);
    ref.invalidate(allOpenVouchersProvider);
    for (final sid in studentIds.toSet()) {
      ref.invalidate(studentVouchersProvider(sid));
    }
    ref.invalidate(defaulterAgingProvider);
    ref.invalidate(dashboardKpisProvider);
    ref.invalidate(dashboardProfitLossProvider);
    ref.invalidate(expensesListProvider);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_isFamilyMode ? "Family " : ""}Fee Collection (Step ${_currentStep + 1} of 3)',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.headingCol(context)),
                      ),
                      Text(
                        _stepSubtitle(),
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 20),
              if (_errorMessage != null) ...[
                ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 12),
              ],

              // Steps View
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(
                  key: ValueKey('$_isFamilyMode-$_currentStep'),
                  child: switch (_currentStep) {
                    0 => _buildStep1SearchStudentOrFamily(),
                    1 => _buildStep2EnterAmount(),
                    2 => _buildStep3Confirm(),
                    _ => const SizedBox.shrink(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stepSubtitle() => switch (_currentStep) {
        0 => _isFamilyMode
            ? 'Select a family / guardian to collect combined sibling dues'
            : 'Search student and choose open voucher',
        1 => _isFamilyMode
            ? 'Enter lump-sum family payment (auto-allocated oldest bill first)'
            : 'Enter payment amount and payment mode',
        _ => 'Confirm payment details to print receipt',
      };

  // ---------------------------------------------------------------------------
  // Step 1: Search Student OR Family & Choose Open Voucher(s)
  // ---------------------------------------------------------------------------

  Widget _buildStep1SearchStudentOrFamily() {
    final studentsAsync = ref.watch(allStudentsProvider);
    final familiesAsync = ref.watch(familiesListProvider);
    final vouchersAsync = ref.watch(allOpenVouchersProvider);
    final q = _searchCtrl.text.trim().toLowerCase();

    final selectedStudentBills = _selectedStudent == null
        ? const <FeeVoucher>[]
        : vouchersAsync.maybeWhen(
            data: (vouchers) => vouchers
                .where((v) =>
                    v.studentId == _selectedStudent!.id &&
                    !v.isPaidInFull &&
                    v.status != VoucherStatus.cancelled)
                .toList()
              ..sort((a, b) => a.dueDate.compareTo(b.dueDate)),
            orElse: () => const <FeeVoucher>[],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Single Student'), icon: Icon(Icons.person_outline, size: 16)),
            ButtonSegment(value: true, label: Text('Family (Siblings)'), icon: Icon(Icons.family_restroom, size: 16)),
          ],
          selected: {_isFamilyMode},
          onSelectionChanged: (set) {
            setState(() {
              _isFamilyMode = set.first;
              _errorMessage = null;
              _selectedStudent = null;
              _selectedVoucher = null;
              _selectedFamily = null;
              _familyOpenBills = const [];
              _amountCtrl.clear();
              _searchCtrl.clear();
            });
          },
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _searchCtrl,
          label: _isFamilyMode
              ? 'Search guardian name, family code, phone, or sibling…'
              : 'Search student name, roll number, or guardian phone…',
          prefixIcon: const Icon(Icons.search, size: 20),
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 230,
          child: !_isFamilyMode
              ? studentsAsync.when(
                  data: (allStudents) {
                    final students = q.isEmpty
                        ? allStudents
                        : allStudents.where((s) {
                            return s.name.toLowerCase().contains(q) ||
                                s.rollNumber.toLowerCase().contains(q) ||
                                s.guardianPhone.toLowerCase().contains(q);
                          }).toList();

                    if (students.isEmpty) {
                      return const Center(child: Text('No matching students found.'));
                    }
                    return ListView.separated(
                      itemCount: students.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, idx) {
                        final s = students[idx];
                        final isSelected = _selectedStudent?.id == s.id;

                        final openVouchers = vouchersAsync.maybeWhen(
                          data: (vouchers) => vouchers
                              .where((v) =>
                                  v.studentId == s.id &&
                                  !v.isPaidInFull &&
                                  v.status != VoucherStatus.cancelled)
                              .toList()
                            ..sort((a, b) => a.dueDate.compareTo(b.dueDate)),
                          orElse: () => <FeeVoucher>[],
                        );
                        final totalOpenPaisa =
                            openVouchers.fold<int>(0, (sum, v) => sum + v.balanceRemaining.paisa);

                        return ListTile(
                          selected: isSelected,
                          selectedTileColor: AppColors.accent.withValues(alpha: 0.08),
                          title: Text('${s.name} (${s.rollNumber})', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('Guardian: ${s.guardianPhone} • Open bills: ${openVouchers.length}'),
                          trailing: openVouchers.isNotEmpty
                              ? Text(
                                  Money(totalOpenPaisa).format(),
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.overdue),
                                )
                              : const Text('Cleared', style: TextStyle(color: AppColors.paid, fontSize: 12)),
                          onTap: () {
                            setState(() {
                              _errorMessage = null;
                              _selectedStudent = s;
                              if (openVouchers.isNotEmpty) {
                                _selectedVoucher = openVouchers.first;
                                _amountCtrl.text =
                                    _selectedVoucher!.balanceRemaining.inRupees.toStringAsFixed(0);
                              } else {
                                _selectedVoucher = null;
                                _amountCtrl.clear();
                              }
                            });
                          },
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                )
              : _buildFamilyList(familiesAsync, studentsAsync, vouchersAsync, q),
        ),
        if (!_isFamilyMode && selectedStudentBills.length > 1) ...[
          const SizedBox(height: 10),
          const Text(
            'Select Voucher to Pay:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: selectedStudentBills.map((v) {
              final chosen = _selectedVoucher?.id == v.id;
              return ChoiceChip(
                selected: chosen,
                label: Text('${v.voucherNumber} (${v.monthYear}) • ${v.balanceRemaining.format()}',
                    style: const TextStyle(fontSize: 12)),
                onSelected: (_) => setState(() {
                  _selectedVoucher = v;
                  _amountCtrl.text = v.balanceRemaining.inRupees.toStringAsFixed(0);
                }),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            const SizedBox(width: 12),
            PrimaryButton(
              label: 'Next: Amount',
              onPressed: (!_isFamilyMode && _selectedStudent != null && _selectedVoucher != null) ||
                      (_isFamilyMode && _selectedFamily != null && _familyOpenBills.isNotEmpty)
                  ? () => setState(() {
                        _errorMessage = null;
                        _currentStep = 1;
                      })
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFamilyList(
    AsyncValue<List<Family>> familiesAsync,
    AsyncValue<List<Student>> studentsAsync,
    AsyncValue<List<FeeVoucher>> vouchersAsync,
    String query,
  ) {
    if (familiesAsync.isLoading || studentsAsync.isLoading || vouchersAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (familiesAsync.hasError) {
      return Center(child: Text('Error loading families: ${familiesAsync.error}'));
    }

    final families = familiesAsync.valueOrNull ?? const <Family>[];
    final students = studentsAsync.valueOrNull ?? const <Student>[];
    final openVouchers = vouchersAsync.valueOrNull ?? const <FeeVoucher>[];

    final filtered = families.where((fam) {
      final siblings = students.where((s) => s.familyId == fam.id).toList();
      if (siblings.isEmpty) return false;
      if (query.isEmpty) return true;
      return fam.guardianName.toLowerCase().contains(query) ||
          fam.familyCode.toLowerCase().contains(query) ||
          fam.guardianPhone.toLowerCase().contains(query) ||
          siblings.any((s) =>
              s.name.toLowerCase().contains(query) || s.rollNumber.toLowerCase().contains(query));
    }).toList();

    if (filtered.isEmpty) {
      return const Center(
        child: Text(
          'No family groups with linked students matched.\nLink siblings to a Family in Students page.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted),
        ),
      );
    }

    return ListView.separated(
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final fam = filtered[idx];
        final siblings = students.where((s) => s.familyId == fam.id).toList();
        final siblingById = {for (final s in siblings) s.id: s};
        final famBills = <({Student student, FeeVoucher voucher})>[];
        for (final v in openVouchers) {
          final child = siblingById[v.studentId];
          if (child != null && !v.isPaidInFull && v.status != VoucherStatus.cancelled) {
            famBills.add((student: child, voucher: v));
          }
        }
        famBills.sort((a, b) {
          final cmp = a.voucher.dueDate.compareTo(b.voucher.dueDate);
          return cmp != 0 ? cmp : a.voucher.id.compareTo(b.voucher.id);
        });

        final combinedPaisa =
            famBills.fold<int>(0, (sum, b) => sum + b.voucher.balanceRemaining.paisa);
        final isSelected = _selectedFamily?.id == fam.id;

        return ListTile(
          selected: isSelected,
          selectedTileColor: AppColors.accent.withValues(alpha: 0.08),
          title: Text(
            '${fam.guardianName} (${fam.familyCode})',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Children: ${siblings.map((s) => s.name).join(", ")} • Open bills: ${famBills.length}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: famBills.isNotEmpty
              ? Text(
                  Money(combinedPaisa).format(),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.overdue),
                )
              : const Text('All Cleared', style: TextStyle(color: AppColors.paid, fontSize: 12)),
          onTap: () {
            setState(() {
              _errorMessage = null;
              _selectedFamily = fam;
              _familyOpenBills = famBills;
              if (famBills.isNotEmpty) {
                _amountCtrl.text = Money(combinedPaisa).inRupees.toStringAsFixed(0);
              } else {
                _amountCtrl.clear();
              }
            });
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Step 2: Enter Amount & Mode
  // ---------------------------------------------------------------------------

  Widget _buildStep2EnterAmount() {
    final enteredRupees = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final previewMoney = enteredRupees > 0 ? Money.fromRupees(enteredRupees) : const Money.zero();
    final allocations = _isFamilyMode ? _computeFamilyAllocations(previewMoney) : const <_AllocatedBill>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.subCardBg(context),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderCol(context)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _isFamilyMode
                      ? 'Family: ${_selectedFamily?.guardianName ?? ""} (${_familyOpenBills.length} open bills)'
                      : 'Voucher: ${_selectedVoucher?.voucherNumber ?? ""}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'Total Due: ${_maxPayable.format()}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.overdue),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _amountCtrl,
          label: _isFamilyMode ? 'Lump-Sum Family Payment (Rs.) *' : 'Payment Amount (Rs.) *',
          keyboardType: TextInputType.number,
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _paymentMode,
          decoration: const InputDecoration(labelText: 'Payment Mode *'),
          items: PaymentModes.dropdownItems,
          onChanged: (val) => setState(() => _paymentMode = val ?? PaymentModes.handCash),
        ),
        if (_requiresReference) ...[
          const SizedBox(height: 12),
          AppTextField(
            controller: _refCtrl,
            label: 'Reference / Transaction ID (TID / Cheque #) *',
            hint: 'e.g. EasyPaisa / JazzCash Trx ID or Bank Ref',
          ),
        ],
        if (_isFamilyMode && allocations.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            'FIFO Allocation Across Siblings:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 130),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: allocations.length,
              itemBuilder: (_, idx) {
                final a = allocations[idx];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${a.student.name} (${a.voucher.voucherNumber})',
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${a.allocated.format()} / ${a.voucher.balanceRemaining.format()}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.paid),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton(
              onPressed: () => setState(() {
                _errorMessage = null;
                _currentStep = 0;
              }),
              child: const Text('Back'),
            ),
            PrimaryButton(
              label: 'Next: Confirm',
              onPressed: () {
                final err = _validateStep2Inputs();
                if (err != null) {
                  setState(() => _errorMessage = err);
                } else {
                  setState(() {
                    _errorMessage = null;
                    _currentStep = 2;
                  });
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step 3: Review & Confirm
  // ---------------------------------------------------------------------------

  Widget _buildStep3Confirm() {
    final enteredRupees = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final enteredMoney = Money.fromRupees(enteredRupees);
    final allocations = _isFamilyMode ? _computeFamilyAllocations(enteredMoney) : const <_AllocatedBill>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.paidBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.paid.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Text(
                enteredMoney.format(),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: AppColors.paid,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _isFamilyMode ? 'Family Payment Confirmation' : 'Payment Confirmation',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!_isFamilyMode) ...[
          _summaryRow('Student Name', _selectedStudent?.name ?? ''),
          _summaryRow('Roll Number', _selectedStudent?.rollNumber ?? ''),
          _summaryRow('Voucher Number', _selectedVoucher?.voucherNumber ?? ''),
        ] else ...[
          _summaryRow('Family / Guardian', '${_selectedFamily?.guardianName ?? ""} (${_selectedFamily?.familyCode ?? ""})'),
          _summaryRow('Bills Settled / Partial', '${allocations.length} sibling voucher(s)'),
          for (final a in allocations)
            _summaryRow(
              '  • ${a.student.name} (${a.voucher.monthYear})',
              a.allocated.format(),
            ),
        ],
        _summaryRow('Payment Mode', PaymentModes.getDisplayName(_paymentMode)),
        if (_refCtrl.text.trim().isNotEmpty) _summaryRow('Ref Number', _refCtrl.text.trim()),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton(
              onPressed: _isLoading ? null : () => setState(() => _currentStep = 1),
              child: const Text('Back'),
            ),
            PrimaryButton(
              label: _isFamilyMode ? 'Confirm & Issue Family Receipts' : 'Confirm & Generate Receipt',
              icon: Icons.print,
              isLoading: _isLoading,
              onPressed: _submitCollection,
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}

class _FamilyReceiptsDialog extends StatelessWidget {
  const _FamilyReceiptsDialog({
    required this.family,
    required this.records,
    this.partialError,
    required this.academyName,
    this.academyPhone,
    this.academyAddress,
    required this.batchNamesById,
  });

  final Family family;
  final List<_FamilyReceiptRecord> records;
  final String? partialError;
  final String academyName;
  final String? academyPhone;
  final String? academyAddress;
  final Map<int, String> batchNamesById;

  @override
  Widget build(BuildContext context) {
    final totalPaid = Money(records.fold<int>(0, (sum, r) => sum + r.payment.amount.paisa));

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Family Fee Collection Complete',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${family.guardianName} (${family.familyCode}) • Total Paid: ${totalPaid.format()}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (partialError != null) ...[
                const SizedBox(height: 10),
                ErrorBanner(message: 'Completed ${records.length} receipt(s), stopped early: $partialError'),
              ],
              const Divider(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: records.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final rec = records[idx];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${rec.student.name} (${rec.student.rollNumber})',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      subtitle: Text(
                        'Receipt ${rec.receipt.receiptNumber} • Voucher ${rec.updatedVoucher.voucherNumber} • Rem: ${rec.updatedVoucher.balanceRemaining.format()}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: OutlinedButton.icon(
                        icon: const Icon(Icons.receipt_long, size: 16),
                        label: const Text('Print / Share'),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => ReceiptDialog(
                              receipt: rec.receipt,
                              studentName: rec.student.name,
                              guardianName: family.guardianName,
                              guardianPhone: family.guardianPhone,
                              voucherNumber: rec.updatedVoucher.voucherNumber,
                              paymentMode: rec.payment.paymentMode,
                              rollNumber: rec.student.rollNumber,
                              academyName: academyName,
                              academyPhone: academyPhone,
                              academyAddress: academyAddress,
                              voucher: rec.updatedVoucher,
                              batchName: batchNamesById[rec.updatedVoucher.batchId],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: PrimaryButton(
                  label: 'Done',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
