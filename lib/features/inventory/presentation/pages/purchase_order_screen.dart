/// Full-Screen Retail Wholesale Purchase Counter Screen.
/// Designed like dedicated shop/store software for recording incoming wholesale stock consignments,
/// supplier bilty bills, supplier khata / payables balance, and cash book outflows with keyboard shortcuts.
library;

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/payment_modes.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../licensing/presentation/widgets/license_gate.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/item_form_dialog.dart';
import '../widgets/supplier_dialog.dart';

class PurchaseOrderScreen extends ConsumerStatefulWidget {
  const PurchaseOrderScreen({super.key});

  @override
  ConsumerState<PurchaseOrderScreen> createState() => _PurchaseOrderScreenState();
}

class _PurchaseLineItem {
  _PurchaseLineItem({
    required this.item,
    required this.quantity,
    required this.unitCostRupees,
  });

  final InventoryItem item;
  int quantity;
  double unitCostRupees;

  double get lineTotal => quantity * unitCostRupees;
}

class _PurchaseOrderScreenState extends ConsumerState<PurchaseOrderScreen> {
  // Focus Nodes for shortcuts
  final _mainFocusNode = FocusNode();
  final _itemFocusNode = FocusNode();
  final _paidFocusNode = FocusNode();
  final _invoiceFocusNode = FocusNode();

  // Purchase details
  late String _purchaseNumber;
  final _invoiceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  int? _selectedSupplierId;
  DateTime _purchaseDate = DateTime.now();

  // Line items
  final List<_PurchaseLineItem> _lines = [];

  // Item Adder builder
  InventoryItem? _selectedItemToAdd;
  final _itemSearchCtrl = TextEditingController();
  final _addQtyCtrl = TextEditingController(text: '10');
  final _addCostCtrl = TextEditingController(text: '0');

  // Payment Settlement
  final _paidCtrl = TextEditingController(text: '0');
  String _paymentMode = PaymentModes.handCash;

  bool _isSaving = false;
  String? _errorMessage;

  // Real-time clock
  late Timer _clockTimer;
  DateTime _currentTime = DateTime.now();

  // Mobile / Tablet Pane switcher (0 = Items Table, 1 = Bill Settlement & Khata)
  int _mobileActivePane = 0;

  @override
  void initState() {
    super.initState();
    _generatePurchaseNumber();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });
  }

  void _generatePurchaseNumber() {
    final now = DateTime.now();
    final d = DateFormat('yyyyMMdd').format(now);
    final t = DateFormat('HHmmss').format(now);
    _purchaseNumber = 'PUR-$d-$t';
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _mainFocusNode.dispose();
    _itemFocusNode.dispose();
    _paidFocusNode.dispose();
    _invoiceFocusNode.dispose();

    _invoiceCtrl.dispose();
    _notesCtrl.dispose();
    _itemSearchCtrl.dispose();
    _addQtyCtrl.dispose();
    _addCostCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Calculations
  // ---------------------------------------------------------------------------

  double get _totalBill {
    return _lines.fold(0.0, (acc, line) => acc + line.lineTotal);
  }

  double get _paidAmount {
    return double.tryParse(_paidCtrl.text.trim()) ?? 0.0;
  }

  double get _balanceDue {
    final bal = _totalBill - _paidAmount;
    return bal < 0 ? 0 : bal;
  }

  // ---------------------------------------------------------------------------
  // Line Item Operations
  // ---------------------------------------------------------------------------
  // Rapid Direct Item Adder (1 Click = Direct Add)
  // ---------------------------------------------------------------------------

  void _addDirectItem(InventoryItem item, {int qty = 10, double? cost}) {
    final existingIdx = _lines.indexWhere((l) => l.item.id == item.id);
    final unitCost = (cost != null && cost > 0) ? cost : (item.unitCost.paisa / 100.0);
    setState(() {
      if (existingIdx >= 0) {
        _lines[existingIdx].quantity += qty;
        if (cost != null && cost > 0) {
          _lines[existingIdx].unitCostRupees = cost;
        }
      } else {
        _lines.add(_PurchaseLineItem(
          item: item,
          quantity: qty,
          unitCostRupees: unitCost,
        ));
      }
      _paidCtrl.text = _totalBill.toStringAsFixed(0);
      _selectedItemToAdd = null;
    });
    _showToast('Added "${item.name}" (+$qty) to consignment');
  }

  void _addLine() {
    if (_selectedItemToAdd == null) {
      _showToast('Please select an item from catalog to add.');
      return;
    }
    final qty = int.tryParse(_addQtyCtrl.text.trim()) ?? 0;
    final cost = double.tryParse(_addCostCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      _showToast('Quantity must be greater than 0.');
      return;
    }

    final existingIdx = _lines.indexWhere((l) => l.item.id == _selectedItemToAdd!.id);
    if (existingIdx >= 0) {
      setState(() {
        _lines[existingIdx].quantity += qty;
        _lines[existingIdx].unitCostRupees = cost;
      });
    } else {
      setState(() {
        _lines.add(_PurchaseLineItem(
          item: _selectedItemToAdd!,
          quantity: qty,
          unitCostRupees: cost,
        ));
      });
    }

    // Reset adder fields and focus next item
    setState(() {
      _selectedItemToAdd = null;
      _addQtyCtrl.text = '10';
      _addCostCtrl.text = '0';
      _paidCtrl.text = _totalBill.toStringAsFixed(0);
    });
    _itemFocusNode.requestFocus();
  }

  void _removeLine(int idx) {
    setState(() {
      _lines.removeAt(idx);
      _paidCtrl.text = _totalBill.toStringAsFixed(0);
    });
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  void _showEditQuantityDialog(int idx) {
    final line = _lines[idx];
    final qtyCtrl = TextEditingController(text: line.quantity.toString());

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Quantity: ${line.item.name}'),
        content: TextField(
          controller: qtyCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Quantity (${line.item.unit})',
            hintText: 'Enter purchase quantity',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (val) {
            final parsed = int.tryParse(val.trim());
            if (parsed != null && parsed > 0) {
              setState(() {
                line.quantity = parsed;
                _paidCtrl.text = _totalBill.toStringAsFixed(0);
              });
              Navigator.of(ctx).pop();
            }
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
            onPressed: () {
              final parsed = int.tryParse(qtyCtrl.text.trim());
              if (parsed != null && parsed > 0) {
                setState(() {
                  line.quantity = parsed;
                  _paidCtrl.text = _totalBill.toStringAsFixed(0);
                });
                Navigator.of(ctx).pop();
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _openCatalogPickerDialog(List<InventoryItem> items) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        String searchQuery = '';

        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
            final filtered = items.where((it) {
              if (searchQuery.isNotEmpty) {
                final q = searchQuery.toLowerCase();
                final nameMatch = it.name.toLowerCase().contains(q);
                final codeMatch = (it.itemCode ?? '').toLowerCase().contains(q);
                final brandMatch = (it.brandName ?? '').toLowerCase().contains(q);
                final catMatch = it.categoryName.toLowerCase().contains(q);
                if (!nameMatch && !codeMatch && !brandMatch && !catMatch) return false;
              }
              return true;
            }).toList();

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880, maxHeight: 620),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: Colors.teal.shade700,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Icon(Icons.grid_view_rounded, color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Product Catalog — Click Any Item to Direct Add',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: isDark ? Colors.white : AppColors.heading,
                                    ),
                                  ),
                                  const Text(
                                    'Every click adds the product directly to your consignment table',
                                    style: TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.teal.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.teal.shade700, width: 0.8),
                            ),
                            child: Text(
                              'Consignment: ${_lines.length} items (${Money.fromRupees(_totalBill).format()})',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Colors.teal.shade900),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                          ),
                        ],
                      ),
                      const Divider(height: 18),

                      // Search filter bar
                      TextField(
                        onChanged: (val) => setDialogState(() => searchQuery = val.trim()),
                        decoration: InputDecoration(
                          hintText: 'Search products by name, brand, SKU code or category...',
                          prefixIcon: const Icon(Icons.search, size: 20, color: Colors.teal),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Product Grid
                      Expanded(
                        child: filtered.isEmpty
                            ? const Center(
                                child: Text('No products matching search criteria.', style: TextStyle(color: Colors.grey)),
                              )
                            : GridView.builder(
                                itemCount: filtered.length,
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: 1.65,
                                ),
                                itemBuilder: (gridCtx, idx) {
                                  final it = filtered[idx];
                                  final inBillCount = _lines
                                      .where((l) => l.item.id == it.id)
                                      .fold(0, (a, b) => a + b.quantity);

                                  return InkWell(
                                    onTap: () {
                                      final qty = int.tryParse(_addQtyCtrl.text.trim()) ?? 10;
                                      _addDirectItem(it, qty: qty > 0 ? qty : 10);
                                      setDialogState(() {});
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: inBillCount > 0 ? Colors.teal.shade600 : (isDark ? Colors.white12 : Colors.black12),
                                          width: inBillCount > 0 ? 1.6 : 1.0,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.02),
                                            blurRadius: 3,
                                            offset: const Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              if (it.brandName != null && it.brandName!.isNotEmpty)
                                                Flexible(
                                                  child: Text(
                                                    it.brandName!,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w600),
                                                  ),
                                                )
                                              else if (it.itemCode != null)
                                                Text(
                                                  it.itemCode!,
                                                  style: const TextStyle(fontSize: 10, color: Colors.blueGrey, fontWeight: FontWeight.bold),
                                                )
                                              else
                                                const SizedBox.shrink(),
                                              if (inBillCount > 0)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                  decoration: BoxDecoration(
                                                    color: Colors.teal.shade700,
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    'In Consignment: $inBillCount',
                                                    style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          Text(
                                            it.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                          ),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Wholesale: ${it.unitCost.format()}',
                                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.teal.shade800),
                                                  ),
                                                  Text(
                                                    'Stock: ${it.quantityOnHand} ${it.unit}',
                                                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                                                  ),
                                                ],
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                                decoration: BoxDecoration(
                                                  color: Colors.teal.withOpacity(0.12),
                                                  borderRadius: BorderRadius.circular(5),
                                                  border: Border.all(color: Colors.teal.shade700, width: 0.8),
                                                ),
                                                child: const Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(Icons.add_shopping_cart, size: 12, color: Colors.teal),
                                                    SizedBox(width: 3),
                                                    Text('+ Add', style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold, fontSize: 11)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),

                      // Footer
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Clicking any item adds +${_addQtyCtrl.text} directly to consignment bill.',
                            style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                          ),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Done & Return to Bill'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.teal.shade800,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            ),
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Keyboard Shortcuts
  // ---------------------------------------------------------------------------

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.f1) {
        if (!_isSaving) {
          _submitPurchase();
        }
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f2) {
        if (_mobileActivePane != 0) setState(() => _mobileActivePane = 0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _itemFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        if (_mobileActivePane != 1) setState(() => _mobileActivePane = 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _paidFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        if (_mobileActivePane != 1) setState(() => _mobileActivePane = 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _invoiceFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f8) {
        _cyclePaymentMode();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.escape) {
        _handleExit();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _cyclePaymentMode() {
    setState(() {
      const modes = [
        PaymentModes.handCash,
        PaymentModes.bank,
        PaymentModes.jazzCash,
        PaymentModes.easyPaisa,
      ];
      final idx = modes.indexOf(_paymentMode);
      _paymentMode = modes[(idx + 1) % modes.length];
    });
  }

  void _handleExit() {
    if (_lines.isNotEmpty) {
      showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Exit Purchase Terminal?'),
          content: const Text('You have unsaved purchase items in this bill. Do you want to discard and exit?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Stay')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Discard & Exit'),
            ),
          ],
        ),
      ).then((confirm) {
        if ((confirm ?? false) && mounted) Navigator.of(context).pop();
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  // ---------------------------------------------------------------------------
  // Submit Purchase
  // ---------------------------------------------------------------------------

  Future<void> _submitPurchase() async {
    if (_isSaving) return;
    // If user currently has an item selected in the adder, auto-add it to consignment!
    if (_selectedItemToAdd != null) {
      _addLine();
    }
    if (_selectedSupplierId == null) {
      _showToast('Please select a supplier for this purchase.');
      return;
    }
    if (_lines.isEmpty) {
      _showToast('Please add at least one line item to the purchase order.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final itemsMapped = _lines.map((l) {
      return (
        itemId: l.item.id,
        quantity: l.quantity,
        unitCost: Money.fromRupees(l.unitCostRupees),
      );
    }).toList();

    final useCase = ref.read(recordPurchaseUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      purchaseNumber: _purchaseNumber,
      supplierId: _selectedSupplierId!,
      items: itemsMapped,
      paidAmount: Money.fromRupees(_paidAmount),
      paymentMode: _paymentMode,
      invoiceNumber: _invoiceCtrl.text.trim().isEmpty ? null : _invoiceCtrl.text.trim(),
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdBy: createdBy,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        ref.invalidate(purchasesProvider);
        ref.invalidate(suppliersProvider);
        ref.invalidate(allInventoryItemsProvider);
        ref.invalidate(inventoryItemsProvider);
        ref.invalidate(inventoryMovementsProvider);
        ref.invalidate(stockValuationProvider);
        ref.invalidate(dashboardProfitLossProvider);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Purchase Bill $_purchaseNumber recorded successfully! Stock and Supplier Khata updated.'),
            backgroundColor: Colors.green.shade800,
          ),
        );

        Navigator.of(context).pop(true);
      },
      onFailure: (f) {
        setState(() {
          _isSaving = false;
          _errorMessage = f.message;
        });
        _showToast('Purchase Failed: ${f.message}');
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LicenseGate(
      showSignOut: false,
      child: Builder(builder: _buildPurchaseWorkspace),
    );
  }

  Widget _buildPurchaseWorkspace(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final suppliersAsync = ref.watch(suppliersProvider);
    final itemsAsync = ref.watch(allInventoryItemsProvider);

    return Focus(
      focusNode: _mainFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        body: SafeArea(
          child: Column(
            children: [
              // 1. Top Header Bar
              _buildTopHeader(isDark),

              // 2. Shortcut Ribbon
              _buildShortcutsRibbon(isDark),

              // 3. Main Workspace
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isTabletOrMobile = constraints.maxWidth < 980;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Supplier & Bill Meta Card
                          _buildSupplierMetaCard(isDark, suppliersAsync),
                          const SizedBox(height: 10),

                          // Rapid Item Adder Bar
                          _buildItemAdderBar(isDark, itemsAsync),
                          const SizedBox(height: 10),

                          if (isTabletOrMobile) ...[
                            SegmentedButton<int>(
                              style: SegmentedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              segments: [
                                ButtonSegment(
                                  value: 0,
                                  icon: const Icon(Icons.inventory_2_outlined, size: 15),
                                  label: Text('Consignment Items (${_lines.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                ),
                                ButtonSegment(
                                  value: 1,
                                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 15),
                                  label: Text('Settlement & Khata (${Money.fromRupees(_totalBill).format()})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                ),
                              ],
                              selected: {_mobileActivePane},
                              onSelectionChanged: (set) => setState(() => _mobileActivePane = set.first),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: _mobileActivePane == 0
                                  ? _buildLinesTable(isDark)
                                  : _buildSettlementDrawer(isDark, suppliersAsync),
                            ),
                          ] else ...[
                            // Main Table & Accounts Drawer side-by-side
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // LEFT: Lines Table (68%)
                                  Expanded(
                                    flex: 7,
                                    child: _buildLinesTable(isDark),
                                  ),
                                  const SizedBox(width: 14),

                                  // RIGHT: Settlement & Payables Drawer (32%)
                                  Expanded(
                                    flex: 3,
                                    child: _buildSettlementDrawer(isDark, suppliersAsync),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Top Header Bar
  // ---------------------------------------------------------------------------

  Widget _buildTopHeader(bool isDark) {
    final timeStr = DateFormat('dd MMM yyyy • hh:mm:ss a').format(_currentTime);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.teal.shade700,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.local_shipping_outlined, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Purchase Terminal',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : AppColors.heading,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.teal.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.teal.shade700, width: 0.8),
                        ),
                        child: Text(
                          'STOCK IN',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Wholesale Consignments & Supplier Bills',
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Purchase # Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.teal.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.teal.withOpacity(0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inventory_2_outlined, size: 15, color: Colors.teal.shade800),
                    const SizedBox(width: 6),
                    Text(
                      _purchaseNumber,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal.shade800),
                    ),
                  ],
                ),
              ),
              // Clock
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.access_time, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Text(
                      timeStr,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
                    ),
                  ],
                ),
              ),
              // Exit
              OutlinedButton.icon(
                icon: const Icon(Icons.close, size: 16),
                label: const Text('Exit [ESC]'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: BorderSide(color: Colors.red.withOpacity(0.5)),
                ),
                onPressed: _handleExit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shortcut Ribbon
  // ---------------------------------------------------------------------------

  Widget _buildShortcutsRibbon(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: isDark ? const Color(0xFF090D16) : const Color(0xFFE2E8F0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Icon(Icons.keyboard_outlined, size: 16, color: Colors.grey),
            const SizedBox(width: 8),
            const Text(
              'SHORTCUTS: ',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.grey),
            ),
            _shortcutChip('F1', 'Save Bill & Update Stock', Colors.green),
            _shortcutChip('F2', 'Focus Add Item', AppColors.accent),
            _shortcutChip('F4', 'Paid Amount', Colors.purple),
            _shortcutChip('F5', 'Supplier Invoice #', Colors.teal),
            _shortcutChip('F8', 'Payment Mode', Colors.indigo),
            _shortcutChip('ESC', 'Exit', Colors.blueGrey),
          ],
        ),
      ),
    );
  }

  Widget _shortcutChip(String keyLabel, String actionLabel, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withOpacity(0.4), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              keyLabel,
              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            actionLabel,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
          ),

        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Supplier & Bill Meta Card
  // ---------------------------------------------------------------------------

  Widget _buildSupplierMetaCard(bool isDark, AsyncValue<List<Supplier>> suppliersAsync) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 750;

          final supplierWidget = suppliersAsync.when(
            data: (suppliers) {
              final validSupplierId = suppliers.any((s) => s.id == _selectedSupplierId) ? _selectedSupplierId : null;
              return Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      value: validSupplierId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Supplier / Distributor *',
                        prefixIcon: Icon(Icons.store_outlined, size: 18),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(),
                      ),
                      items: suppliers.map((s) {
                        return DropdownMenuItem(
                          value: s.id,
                          child: Text(
                            '${s.name} (Khata: ${s.currentBalance.format()})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (id) => setState(() => _selectedSupplierId = id),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.person_add_alt, color: AppColors.accent),
                    tooltip: 'Add New Supplier',
                    onPressed: () async {
                      final created = await showDialog<bool>(
                        context: context,
                        builder: (_) => const SupplierFormDialog(),
                      );
                      if (created ?? false) {
                        ref.invalidate(suppliersProvider);
                      }
                    },
                  ),
                ],
              );
            },
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Error loading suppliers: $e'),
          );

          final invoiceWidget = TextField(
            controller: _invoiceCtrl,
            focusNode: _invoiceFocusNode,
            decoration: const InputDecoration(
              labelText: 'Supplier Invoice / Bilty # [F5]',
              hintText: 'e.g. INV-98213 / BL-402',
              prefixIcon: Icon(Icons.confirmation_number_outlined, size: 18),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              border: OutlineInputBorder(),
            ),
          );

          final dateWidget = InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _purchaseDate,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 30)),
              );
              if (picked != null) setState(() => _purchaseDate = picked);
            },
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date',
                prefixIcon: Icon(Icons.calendar_today, size: 16),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(),
              ),
              child: Text(
                DateFormat('dd/MM/yyyy').format(_purchaseDate),
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                supplierWidget,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(flex: 3, child: invoiceWidget),
                    const SizedBox(width: 8),
                    Expanded(flex: 2, child: dateWidget),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 4, child: supplierWidget),
              const SizedBox(width: 12),
              Expanded(flex: 3, child: invoiceWidget),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: dateWidget),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Rapid Item Adder Bar (Instant Autocomplete & 1-Click Direct Add)
  // ---------------------------------------------------------------------------

  Widget _buildItemAdderBar(bool isDark, AsyncValue<List<InventoryItem>> itemsAsync) {
    return itemsAsync.when(
      data: (items) {
        if (items.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.amber.shade700),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.amber, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'No items in catalog yet. Click [+ New Product] to add your first product.',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Product'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final created = await showDialog<bool>(
                      context: context,
                      builder: (_) => const ItemFormDialog(),
                    );
                    if (created ?? false) {
                      ref.invalidate(allInventoryItemsProvider);
                      ref.invalidate(inventoryItemsProvider);
                    }
                  },
                ),
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 680;

              final autocompleteField = RawAutocomplete<InventoryItem>(
                focusNode: _itemFocusNode,
                textEditingController: _itemSearchCtrl,
                optionsBuilder: (TextEditingValue textEditingValue) {
                  final query = textEditingValue.text.toLowerCase().trim();
                  if (query.isEmpty) {
                    return items.take(20);
                  }
                  return items.where((it) {
                    final nameMatch = it.name.toLowerCase().contains(query);
                    final codeMatch = it.itemCode != null && it.itemCode!.toLowerCase().contains(query);
                    final brandMatch = it.brandName != null && it.brandName!.toLowerCase().contains(query);
                    final catMatch = it.categoryName.toLowerCase().contains(query);
                    return nameMatch || codeMatch || brandMatch || catMatch;
                  });
                },
                displayStringForOption: (InventoryItem option) => option.name,
                onSelected: (InventoryItem selection) {
                  final qty = int.tryParse(_addQtyCtrl.text.trim()) ?? 10;
                  _addDirectItem(selection, qty: qty > 0 ? qty : 10);
                  _itemSearchCtrl.clear();
                  _itemFocusNode.requestFocus();
                },
                fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: InputDecoration(
                      labelText: 'Search & Direct Add Item [F2]',
                      hintText: 'Type item name, brand or code... (Click item = direct add)',
                      prefixIcon: const Icon(Icons.search, size: 20, color: Colors.teal),
                      suffixIcon: controller.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                controller.clear();
                                setState(() {});
                              },
                            )
                          : const Icon(Icons.touch_app, size: 18, color: Colors.teal),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onSubmitted: (_) => onFieldSubmitted(),
                  );
                },
                optionsViewBuilder: (context, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 580,
                        constraints: const BoxConstraints(maxHeight: 320),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isDark ? Colors.white24 : Colors.teal.shade300, width: 1.5),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              color: Colors.teal.shade800,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '⚡ CLICK ANY ITEM TO DIRECTLY ADD (+${_addQtyCtrl.text} Qty)',
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    '${options.length} found',
                                    style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            Flexible(
                              child: ListView.separated(
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                itemCount: options.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (ctx, idx) {
                                  final it = options.elementAt(idx);
                                  return InkWell(
                                    onTap: () => onSelected(it),
                                    hoverColor: Colors.teal.withOpacity(0.08),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: Colors.teal.withOpacity(0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Icon(Icons.add_shopping_cart, size: 16, color: Colors.teal),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  it.name,
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                Row(
                                                  children: [
                                                    if (it.itemCode != null)
                                                      Text(
                                                        'Code: ${it.itemCode} • ',
                                                        style: const TextStyle(fontSize: 10.5, color: Colors.blueGrey),
                                                      ),
                                                    if (it.brandName != null)
                                                      Text(
                                                        'Brand: ${it.brandName} • ',
                                                        style: const TextStyle(fontSize: 10.5, color: Colors.grey),
                                                      ),
                                                    Text(
                                                      'Current Stock: ${it.quantityOnHand} ${it.unit}',
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        color: it.quantityOnHand <= 0 ? Colors.red : Colors.green.shade700,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                'Cost: ${it.unitCost.format()}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 13,
                                                  color: Colors.teal.shade800,
                                                ),
                                              ),
                                              const Text(
                                                '1-Click Add ➔',
                                                style: TextStyle(fontSize: 10, color: Colors.teal, fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );

              final controls = Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 80,
                    child: TextField(
                      controller: _addQtyCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        labelText: 'Add Qty',
                        hintText: '10',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.grid_view_rounded, size: 15),
                    label: const Text('Catalog Picker', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _openCatalogPickerDialog(items),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_box_outlined, color: AppColors.accent, size: 22),
                    tooltip: 'Create New Catalog Item',
                    onPressed: () async {
                      final created = await showDialog<bool>(
                        context: context,
                        builder: (_) => const ItemFormDialog(),
                      );
                      if (created ?? false) {
                        ref.invalidate(allInventoryItemsProvider);
                        ref.invalidate(inventoryItemsProvider);
                      }
                    },
                  ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    autocompleteField,
                    const SizedBox(height: 8),
                    controls,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(flex: 6, child: autocompleteField),
                  const SizedBox(width: 8),
                  controls,
                ],
              );
            },
          ),
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text('Error loading catalog: $e'),
    );
  }

  // ---------------------------------------------------------------------------
  // LEFT: Consignment Lines Table
  // ---------------------------------------------------------------------------

  Widget _buildLinesTable(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Purchased Items Consignment (${_lines.length} items)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              if (_lines.isNotEmpty)
                Text(
                  'Consignment Total: ${Money.fromRupees(_totalBill).format()}',
                  style: TextStyle(fontWeight: FontWeight.w900, color: Colors.teal.shade800, fontSize: 13),
                ),
            ],
          ),
          const SizedBox(height: 10),

          Expanded(
            child: _lines.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 52, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        const Text(
                          'No products added to this purchase yet.\nUse the search bar above [F2] or click "Catalog Picker" to add items directly with one click.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.4),
                        ),
                      ],
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        child: Scrollbar(
                          thumbVisibility: true,
                          notificationPredicate: (notif) => notif.depth == 1,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: constraints.maxWidth),
                              child: DataTable(
                                headingRowHeight: 38,
                                dataRowMinHeight: 44,
                                dataRowMaxHeight: 52,
                                columns: const [
                                  DataColumn(label: Text('#', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Item Code', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Item Description', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Brand', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Quantity', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Wholesale Cost', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Line Total', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Action', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                                rows: _lines.asMap().entries.map((entry) {
                                  final idx = entry.key;
                                  final l = entry.value;

                                  return DataRow(
                                    cells: [
                                      DataCell(Text('${idx + 1}')),
                                      DataCell(Text(l.item.itemCode ?? '-', style: const TextStyle(color: Colors.blueGrey))),
                                      DataCell(Text(l.item.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                                      DataCell(Text(l.item.brandName ?? '-')),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            InkWell(
                                              onTap: () {
                                                if (l.quantity > 1) {
                                                  setState(() {
                                                    l.quantity--;
                                                    _paidCtrl.text = _totalBill.toStringAsFixed(0);
                                                  });
                                                } else {
                                                  _removeLine(idx);
                                                }
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(3),
                                                decoration: BoxDecoration(
                                                  border: Border.all(color: Colors.grey.shade400),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Icon(Icons.remove, size: 14),
                                              ),
                                            ),
                                            Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 8),
                                              child: InkWell(
                                                onTap: () => _showEditQuantityDialog(idx),
                                                borderRadius: BorderRadius.circular(4),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: Colors.teal.withOpacity(0.08),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: Colors.teal.shade200),
                                                  ),
                                                  child: Text(
                                                    '${l.quantity} ${l.item.unit}',
                                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            InkWell(
                                              onTap: () {
                                                setState(() {
                                                  l.quantity++;
                                                  _paidCtrl.text = _totalBill.toStringAsFixed(0);
                                                });
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(3),
                                                decoration: BoxDecoration(
                                                  border: Border.all(color: Colors.grey.shade400),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Icon(Icons.add, size: 14),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      DataCell(
                                        SizedBox(
                                          width: 100,
                                          height: 32,
                                          child: TextFormField(
                                            initialValue: l.unitCostRupees.toStringAsFixed(0),
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                            decoration: const InputDecoration(
                                              prefixText: 'Rs ',
                                              prefixStyle: TextStyle(fontSize: 10, color: Colors.grey),
                                              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                              border: OutlineInputBorder(),
                                              isDense: true,
                                            ),
                                            onChanged: (val) {
                                              final parsed = double.tryParse(val.trim());
                                              if (parsed != null && parsed >= 0) {
                                                setState(() {
                                                  l.unitCostRupees = parsed;
                                                  _paidCtrl.text = _totalBill.toStringAsFixed(0);
                                                });
                                              }
                                            },
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          Money.fromRupees(l.lineTotal).format(),
                                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal.shade800),
                                        ),
                                      ),
                                      DataCell(
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                          onPressed: () => _removeLine(idx),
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
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // RIGHT: Settlement & Payables Drawer (Wrapped in SingleChildScrollView, NO OVERFLOW)
  // ---------------------------------------------------------------------------

  Widget _buildSettlementDrawer(bool isDark, AsyncValue<List<Supplier>> suppliersAsync) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined, size: 18, color: AppColors.accent),
                SizedBox(width: 8),
                Text('Settlement & Supplier Khata', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ],
            ),
            const Divider(height: 16),

            // Total Bill Highlight
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.teal.shade700, width: 1.2),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('TOTAL BILL:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(
                    Money.fromRupees(_totalBill).format(),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.teal.shade900),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Payment Mode [F8]
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Payment Mode [F8]:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                DropdownButton<String>(
                  value: _paymentMode,
                  isDense: true,
                  underline: const SizedBox.shrink(),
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
              ],
            ),
            const SizedBox(height: 10),

            // Amount Paid [F4]
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Amount Paid [F4]:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                SizedBox(
                  width: 120,
                  height: 34,
                  child: TextField(
                    controller: _paidCtrl,
                    focusNode: _paidFocusNode,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Quick Paid Helper buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => setState(() => _paidCtrl.text = _totalBill.toStringAsFixed(0)),
                    child: const Text('Full Paid'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => setState(() => _paidCtrl.text = '0'),
                    child: const Text('Udhar (0 Paid)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Balance Due (Khata Payable Addition)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _balanceDue > 0 ? Colors.red.shade50 : Colors.green.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _balanceDue > 0 ? Colors.red.shade300 : Colors.green.shade300,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Added to Supplier Khata:',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _balanceDue > 0 ? Colors.red.shade900 : Colors.green.shade900,
                    ),
                  ),
                  Text(
                    Money.fromRupees(_balanceDue).format(),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: _balanceDue > 0 ? Colors.red.shade900 : Colors.green.shade900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Remarks / Notes
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Bilty Remarks / Notes (Optional)',
                hintText: 'e.g. Received via TCS, carton 3...',
                contentPadding: EdgeInsets.all(8),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center,
                ),
              ),

            // Big Save Button [F1]
            ElevatedButton.icon(
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle, size: 20),
              label: Text(
                _isSaving ? 'SAVING PURCHASE...' : 'SAVE BILL & STOCK IN [F1]',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 0.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal.shade800,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _isSaving ? null : _submitPurchase,
            ),

          ],
        ),
      ),
    );
  }
}
