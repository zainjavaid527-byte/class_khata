/// Professional Point of Sale (POS) / Sale Order Dialog (responsive).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/error_banner.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../students/presentation/providers/student_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';

class SaleFormDialog extends ConsumerStatefulWidget {
  const SaleFormDialog({super.key});

  @override
  ConsumerState<SaleFormDialog> createState() => _SaleFormDialogState();
}

class _SaleLineDraft {
  _SaleLineDraft({
    required this.item,
    required this.quantity,
    required this.unitPriceRupees,
  });

  InventoryItem item;
  int quantity;
  double unitPriceRupees;

  double get totalRupees => quantity * unitPriceRupees;
}

class _SaleFormDialogState extends ConsumerState<SaleFormDialog> {
  // Breakpoints
  static const double _fullScreenBreakpoint = 600;
  static const double _compactBreakpoint = 720;
  static const double _shortHeightBreakpoint = 720;

  final _customerNameCtrl = TextEditingController(text: 'Walk-in Customer');
  final _customerPhoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');

  String _customerType = 'walk_in';
  int? _selectedStudentId;
  String _paymentMode = 'cash';
  late String _saleNumber;

  final List<_SaleLineDraft> _lines = [];
  InventoryItem? _selectedItemToAdd;
  final _addQtyCtrl = TextEditingController(text: '1');
  final _addPriceCtrl = TextEditingController(text: '0');

  bool _isLoading = false;
  bool _paidEdited = false; // true once user manually types "Cash Received"
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final dateStr = DateFormat('yyyyMMdd').format(now);
    final timeStr = DateFormat('HHmmss').format(now);
    _saleNumber = 'INV-$dateStr-$timeStr';

    _discountCtrl.addListener(_onDiscountChanged);
  }

  void _onDiscountChanged() {
    if (!_paidEdited) {
      _paidCtrl.text = _netTotalRupees.toStringAsFixed(0);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _discountCtrl.removeListener(_onDiscountChanged);
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _notesCtrl.dispose();
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    _addQtyCtrl.dispose();
    _addPriceCtrl.dispose();
    super.dispose();
  }

  // ───────────────────────── Calculations ─────────────────────────

  double get _subtotalRupees {
    return _lines.fold(0.0, (acc, line) => acc + line.totalRupees);
  }

  double get _discountRupees {
    return double.tryParse(_discountCtrl.text.trim()) ?? 0.0;
  }

  double get _netTotalRupees {
    final net = _subtotalRupees - _discountRupees;
    return net < 0 ? 0 : net;
  }

  double get _paidRupees {
    return double.tryParse(_paidCtrl.text.trim()) ?? _netTotalRupees;
  }

  double get _changeRupees {
    final change = _paidRupees - _netTotalRupees;
    return change > 0 ? change : 0.0;
  }

  // ───────────────────────── Actions ─────────────────────────

  void _addItemLine() {
    if (_selectedItemToAdd == null) return;
    final qty = int.tryParse(_addQtyCtrl.text.trim()) ?? 1;
    final price = double.tryParse(_addPriceCtrl.text.trim()) ?? 0;

    if (qty <= 0) {
      setState(() => _errorMessage = 'Quantity must be at least 1.');
      return;
    }

    if (qty > _selectedItemToAdd!.quantityOnHand) {
      setState(() => _errorMessage =
          'Insufficient stock! Only ${_selectedItemToAdd!.quantityOnHand} available on hand.');
      return;
    }

    // Check if already in lines
    final existingIndex = _lines.indexWhere((l) => l.item.id == _selectedItemToAdd!.id);
    if (existingIndex >= 0) {
      final newQty = _lines[existingIndex].quantity + qty;
      if (newQty > _selectedItemToAdd!.quantityOnHand) {
        setState(() => _errorMessage =
            'Insufficient stock! Total requested ($newQty) exceeds stock on hand (${_selectedItemToAdd!.quantityOnHand}).');
        return;
      }
      _lines[existingIndex].quantity = newQty;
      _lines[existingIndex].unitPriceRupees = price;
    } else {
      _lines.add(_SaleLineDraft(
        item: _selectedItemToAdd!,
        quantity: qty,
        unitPriceRupees: price,
      ));
    }

    _selectedItemToAdd = null;
    _addQtyCtrl.text = '1';
    _addPriceCtrl.text = '0';
    _paidEdited = false;
    _paidCtrl.text = _netTotalRupees.toStringAsFixed(0);
    setState(() => _errorMessage = null);
  }

  void _removeLine(int index) {
    setState(() {
      _lines.removeAt(index);
      _paidEdited = false;
      _paidCtrl.text = _netTotalRupees.toStringAsFixed(0);
    });
  }

  Future<void> _submitSale() async {
    if (_lines.isEmpty) {
      setState(() => _errorMessage = 'Please add at least one item to the sale.');
      return;
    }

    final custName = _customerNameCtrl.text.trim();
    if (custName.isEmpty) {
      setState(() => _errorMessage = 'Customer name is required.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final itemsMapped = _lines.map((l) {
      return (
        itemId: l.item.id,
        quantity: l.quantity,
        unitCost: l.item.unitCost,
        unitPrice: Money.fromRupees(l.unitPriceRupees),
      );
    }).toList();

    final useCase = ref.read(recordSaleUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      saleNumber: _saleNumber,
      customerName: custName,
      customerPhone: _customerPhoneCtrl.text.trim().isEmpty ? null : _customerPhoneCtrl.text.trim(),
      customerType: _customerType,
      studentId: _selectedStudentId,
      totalAmount: Money.fromRupees(_subtotalRupees),
      discountAmount: Money.fromRupees(_discountRupees),
      netAmount: Money.fromRupees(_netTotalRupees),
      paidAmount: Money.fromRupees(_paidRupees),
      changeAmount: Money.fromRupees(_changeRupees),
      paymentMode: _paymentMode,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      items: itemsMapped,
      createdBy: createdBy,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (sale) {
        ref.invalidate(allInventoryItemsProvider);
        ref.invalidate(inventoryItemsProvider);
        ref.invalidate(salesProvider);
        ref.invalidate(stockValuationProvider);
        ref.invalidate(lowStockAlertsProvider);
        Navigator.of(context).pop(sale);
      },
      onFailure: (f) => setState(() {
        _isLoading = false;
        _errorMessage = f.message;
      }),
    );
  }

  // ───────────────────────── Build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isFullScreen = size.width < _fullScreenBreakpoint;
    final isCompact = size.width < _compactBreakpoint;
    // When the layout is narrow or the window is short, the middle part scrolls.
    final scrollBody = isCompact || size.height < _shortHeightBreakpoint;
    final pad = isFullScreen ? 12.0 : 24.0;

    final content = Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(isCompact),
          SizedBox(height: isCompact ? 12 : 16),
          if (scrollBody)
            Expanded(
              child: SingleChildScrollView(
                child: _buildBodyContent(isCompact, scrollBody: true),
              ),
            )
          else
            Expanded(child: _buildBodyContent(isCompact, scrollBody: false)),
          SizedBox(height: isCompact ? 12 : 16),
          _buildActions(isCompact),
        ],
      ),
    );

    return Dialog(
      insetPadding: isFullScreen
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isFullScreen ? 0 : 12),
      ),
      child: isFullScreen
          ? SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: SafeArea(child: content),
            )
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 880,
                maxHeight: size.height - 48 < 850 ? size.height - 48 : 850,
              ),
              child: content,
            ),
    );
  }

  /// Body = error banner + customer + item adder + lines + totals.
  Widget _buildBodyContent(bool compact, {required bool scrollBody}) {
    return Column(
      mainAxisSize: scrollBody ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_errorMessage != null) ...[
          ErrorBanner(message: _errorMessage!),
          const SizedBox(height: 12),
        ],
        _buildCustomerSection(compact),
        const SizedBox(height: 14),
        _buildItemAdder(compact),
        const SizedBox(height: 12),
        if (scrollBody)
          _buildLinesList(compact, scrollBody: true)
        else
          Expanded(child: _buildLinesList(compact, scrollBody: false)),
        const SizedBox(height: 12),
        _buildBottomSection(compact),
      ],
    );
  }

  // ───────────────────────── Header ─────────────────────────

  Widget _buildHeader(bool compact) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.accent.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.point_of_sale, color: AppColors.accent, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                compact ? 'POS Order' : 'Point of Sale (POS) Order',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headingCol(context),
                ),
              ),
              Text(
                'Invoice #: $_saleNumber',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  // ───────────────────────── Customer section ─────────────────────────

  Widget _buildCustomerSection(bool compact) {
    final studentsAsync = ref.watch(allStudentsProvider);

    final typeField = DropdownButtonFormField<String>(
      isExpanded: true,
      value: _customerType,
      decoration: const InputDecoration(
        labelText: 'Customer Type',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: const [
        DropdownMenuItem(value: 'walk_in', child: Text('Walk-in Customer')),
        DropdownMenuItem(value: 'student', child: Text('Enrolled Student')),
        DropdownMenuItem(value: 'staff', child: Text('Staff Member')),
      ],
      onChanged: (val) {
        if (val != null) {
          setState(() {
            _customerType = val;
            if (val == 'walk_in') {
              _customerNameCtrl.text = 'Walk-in Customer';
              _selectedStudentId = null;
            }
          });
        }
      },
    );

    final Widget nameOrStudentField = _customerType == 'student'
        ? studentsAsync.when(
            data: (students) => DropdownButtonFormField<int?>(
              isExpanded: true,
              value: _selectedStudentId,
              decoration: const InputDecoration(
                labelText: 'Select Student',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: students
                  .map((s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          '${s.name} (${s.rollNumber})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: (id) {
                setState(() {
                  _selectedStudentId = id;
                  if (id != null) {
                    final st = students.firstWhere((s) => s.id == id);
                    _customerNameCtrl.text = st.name;
                    _customerPhoneCtrl.text = st.guardianPhone;
                  }
                });
              },
            ),
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Error loading students: $e'),
          )
        : AppTextField(
            controller: _customerNameCtrl,
            label: 'Customer Name *',
          );

    final phoneField = AppTextField(
      controller: _customerPhoneCtrl,
      label: 'Phone (Optional)',
    );

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: AppColors.subCardBg(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                typeField,
                const SizedBox(height: 12),
                nameOrStudentField,
                const SizedBox(height: 12),
                phoneField,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: typeField),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: nameOrStudentField),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: phoneField),
              ],
            ),
    );
  }

  // ───────────────────────── Item adder ─────────────────────────

  Widget _buildItemAdder(bool compact) {
    final itemsAsync = ref.watch(allInventoryItemsProvider);

    final itemDropdown = itemsAsync.when(
      data: (items) {
        final inStockItems = items.where((i) => i.quantityOnHand > 0).toList();
        return DropdownButtonFormField<InventoryItem?>(
          isExpanded: true,
          value: _selectedItemToAdd,
          decoration: const InputDecoration(
            labelText: 'Select Item to Add',
            hintText: 'Search or select inventory item',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: inStockItems
              .map((it) => DropdownMenuItem(
                    value: it,
                    child: Text(
                      '${it.name} [Stock: ${it.quantityOnHand} ${it.unit}] - Rs. ${(it.sellingPrice.paisa / 100).toStringAsFixed(0)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(),
          onChanged: (item) {
            setState(() {
              _selectedItemToAdd = item;
              if (item != null) {
                _addPriceCtrl.text = (item.sellingPrice.paisa / 100).toStringAsFixed(0);
              }
            });
          },
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Error: $e'),
    );

    final qtyField = AppTextField(
      controller: _addQtyCtrl,
      label: 'Qty',
      keyboardType: TextInputType.number,
    );

    final priceField = AppTextField(
      controller: _addPriceCtrl,
      label: 'Price (PKR)',
      keyboardType: TextInputType.number,
    );

    final addButton = PrimaryButton(
      label: 'Add Line',
      icon: Icons.add_shopping_cart,
      onPressed: _addItemLine,
    );

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.borderCol(context)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                itemDropdown,
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: qtyField),
                    const SizedBox(width: 10),
                    Expanded(child: priceField),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: addButton),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: itemDropdown),
                const SizedBox(width: 10),
                SizedBox(width: 90, child: qtyField),
                const SizedBox(width: 10),
                SizedBox(width: 110, child: priceField),
                const SizedBox(width: 10),
                addButton,
              ],
            ),
    );
  }

  // ───────────────────────── Lines list ─────────────────────────

  Widget _buildLinesList(bool compact, {required bool scrollBody}) {
    if (_lines.isEmpty) {
      final empty = Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: scrollBody ? 32 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_basket_outlined, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 8),
              const Text('No items added to invoice yet.',
                  style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
      return empty;
    }

    final cardShape = RoundedRectangleBorder(
      side: BorderSide(color: AppColors.borderCol(context)),
      borderRadius: BorderRadius.circular(8),
    );

    if (scrollBody) {
      // Inside a parent scroll view: render as a plain column.
      return Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
        child: Column(
          children: [
            for (int i = 0; i < _lines.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _buildLineTile(_lines[i], i, compact),
            ],
          ],
        ),
      );
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: cardShape,
      child: ListView.separated(
        itemCount: _lines.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (ctx, idx) => _buildLineTile(_lines[idx], idx, compact),
      ),
    );
  }

  Widget _buildLineTile(_SaleLineDraft line, int idx, bool compact) {
    final brand = line.item.brandName != null ? '  • Brand: ${line.item.brandName}' : '';
    final subtitleText =
        '${line.quantity} ${line.item.unit} x Rs. ${line.unitPriceRupees.toStringAsFixed(2)}$brand';

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.item.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Rs. ${line.totalRupees.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
              onPressed: () => _removeLine(idx),
            ),
          ],
        ),
      );
    }

    return ListTile(
      title: Text(line.item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitleText),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Rs. ${line.totalRupees.toStringAsFixed(2)}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
            onPressed: () => _removeLine(idx),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Bottom: payment + totals ─────────────────────────

  Widget _buildBottomSection(bool compact) {
    final paymentColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          value: _paymentMode,
          decoration: const InputDecoration(
            labelText: 'Payment Mode',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: const [
            DropdownMenuItem(value: 'cash', child: Text('Cash Counter')),
            DropdownMenuItem(value: 'bank_transfer', child: Text('Bank Transfer / Online')),
            DropdownMenuItem(value: 'easypaisa', child: Text('EasyPaisa')),
            DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash')),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _paymentMode = val);
          },
        ),
        const SizedBox(height: 8),
        AppTextField(
          controller: _notesCtrl,
          label: 'Sale Notes / Remarks',
          hint: 'Optional notes',
        ),
      ],
    );

    final totalsColumn = Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Subtotal:', style: TextStyle(fontWeight: FontWeight.w500)),
            Text('Rs. ${_subtotalRupees.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Discount (PKR):'),
            _compactNumberField(_discountCtrl),
          ],
        ),
        const Divider(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Net Payable:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Rs. ${_netTotalRupees.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.accent),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Cash Received:'),
            _compactNumberField(
              _paidCtrl,
              onChanged: (_) => setState(() => _paidEdited = true),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Change Due:', style: TextStyle(fontWeight: FontWeight.w500)),
            Text(
              'Rs. ${_changeRupees.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.green),
            ),
          ],
        ),
      ],
    );

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.subCardBg(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                paymentColumn,
                const SizedBox(height: 16),
                totalsColumn,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: paymentColumn),
                const SizedBox(width: 24),
                Expanded(flex: 4, child: totalsColumn),
              ],
            ),
    );
  }

  Widget _compactNumberField(
    TextEditingController controller, {
    ValueChanged<String>? onChanged,
  }) {
    return SizedBox(
      width: 120,
      height: 36,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        onChanged: onChanged,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  // ───────────────────────── Action buttons ─────────────────────────

  Widget _buildActions(bool compact) {
    final submitButton = PrimaryButton(
      label: compact ? 'Complete Sale' : 'Complete Sale & Save Invoice',
      icon: Icons.check_circle_outline,
      isLoading: _isLoading,
      onPressed: _submitSale,
    );

    final cancelButton = TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Cancel'),
    );

    if (compact) {
      return Row(
        children: [
          cancelButton,
          const SizedBox(width: 8),
          Expanded(child: submitButton),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        cancelButton,
        const SizedBox(width: 14),
        submitButton,
      ],
    );
  }
}