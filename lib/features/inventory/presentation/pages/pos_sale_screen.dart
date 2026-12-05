/// Full-Screen Retail Point of Sale (POS) Counter Screen (Responsive).
///
/// Responsive tiers:
///  - Phone   (< 600px)   : compact header, no shortcut ribbon, Items/Cart switcher,
///                          2-column product grid, stacked customer fields.
///  - Tablet  (600-980px) : Items/Cart switcher, full header + ribbon.
///  - Desktop (>= 980px)  : items catalog left, billing register right
///                          (register gets wider on very large screens).
///  - Short height (< 720px): the register scrolls, checkout buttons stay pinned.
library;

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/money/money.dart';
import '../../../../core/security/permission_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../licensing/presentation/widgets/license_gate.dart';
import '../../../students/presentation/providers/student_providers.dart';
import '../../domain/entities/inventory_entities.dart';
import '../providers/inventory_providers.dart';
import '../widgets/sale_receipt_dialog.dart';

class PosSaleScreen extends ConsumerStatefulWidget {
  const PosSaleScreen({super.key});

  @override
  ConsumerState<PosSaleScreen> createState() => _PosSaleScreenState();
}

class _PosCartItem {
  _PosCartItem({
    required this.item,
    required this.quantity,
    required this.unitPriceRupees,
  });

  final InventoryItem item;
  int quantity;
  double unitPriceRupees;

  double get lineTotal => quantity * unitPriceRupees;
}

class _PosSaleScreenState extends ConsumerState<PosSaleScreen> {
  // Breakpoints
  static const double _phoneBreakpoint = 600; // below: compact phone UI
  static const double _splitBreakpoint = 980; // below: Items/Cart switcher
  static const double _headerBreakpoint = 760; // below: header stacks
  static const double _tightHeight = 720; // below: register scrolls

  // Focus Nodes for keyboard shortcuts
  final _mainFocusNode = FocusNode();
  final _searchFocusNode = FocusNode();
  final _discountFocusNode = FocusNode();
  final _paidFocusNode = FocusNode();

  // Search & Filters
  final _searchCtrl = TextEditingController();
  int? _selectedCategoryId;
  int? _selectedBrandId;
  String _itemSearch = '';

  // Narrow layout pane: 0 = items, 1 = cart
  int _mobileTab = 0;

  // Invoice & Customer Info
  late String _saleNumber;
  String _customerType = 'walk_in'; // 'walk_in', 'student', 'staff'
  int? _selectedStudentId;
  final _customerNameCtrl = TextEditingController(text: 'Walk-in Customer');
  final _customerPhoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  // Billing & Payment
  final List<_PosCartItem> _cart = [];
  final _discountCtrl = TextEditingController(text: '0');
  final _paidCtrl = TextEditingController(text: '0');
  String _paymentMode = 'cash'; // 'cash', 'bank', 'easypaisa', 'jazzcash'

  bool _isCheckingOut = false;
  String? _errorMessage;
  bool _inStockOnly = true;

  // Real-time Clock
  late Timer _clockTimer;
  DateTime _currentTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    _generateInvoiceNumber();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });

    _discountCtrl.addListener(() => setState(() {}));
  }

  void _generateInvoiceNumber() {
    final now = DateTime.now();
    final d = DateFormat('yyyyMMdd').format(now);
    final t = DateFormat('HHmmss').format(now);
    _saleNumber = 'INV-$d-$t';
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _mainFocusNode.dispose();
    _searchFocusNode.dispose();
    _discountFocusNode.dispose();
    _paidFocusNode.dispose();

    _searchCtrl.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _notesCtrl.dispose();
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Calculations
  // ---------------------------------------------------------------------------

  double get _subtotal => _cart.fold(0.0, (acc, item) => acc + item.lineTotal);

  double get _discount => double.tryParse(_discountCtrl.text.trim()) ?? 0.0;

  double get _netTotal {
    final net = _subtotal - _discount;
    return net < 0 ? 0 : net;
  }

  double get _cashPaid {
    final raw = _paidCtrl.text.trim();
    if (raw.isEmpty) return 0.0;
    return double.tryParse(raw) ?? 0.0;
  }

  double get _changeDue {
    final change = _cashPaid - _netTotal;
    return change < 0 ? 0 : change;
  }

  double get _balanceDue {
    final diff = _netTotal - _cashPaid;
    return diff > 0 ? diff : 0.0;
  }

  bool get _isUdharSale => _balanceDue > 0;

  // ---------------------------------------------------------------------------
  // Cart Actions
  // ---------------------------------------------------------------------------

  void _addToCart(InventoryItem item) {
    if (item.quantityOnHand <= 0) {
      _showToast('Item "${item.name}" is out of stock!');
      return;
    }

    final existingIdx = _cart.indexWhere((c) => c.item.id == item.id);
    if (existingIdx >= 0) {
      final current = _cart[existingIdx];
      if (current.quantity + 1 > item.quantityOnHand) {
        _showToast('Cannot add more! Only ${item.quantityOnHand} available in stock.');
        return;
      }
      setState(() {
        current.quantity += 1;
        _paidCtrl.text = _netTotal.toStringAsFixed(0);
      });
    } else {
      setState(() {
        _cart.add(_PosCartItem(
          item: item,
          quantity: 1,
          unitPriceRupees: item.sellingPrice.inRupees,
        ));
        _paidCtrl.text = _netTotal.toStringAsFixed(0);
      });
    }
  }

  void _incrementQty(int idx) {
    final c = _cart[idx];
    if (c.quantity + 1 > c.item.quantityOnHand) {
      _showToast('Stock limit reached (${c.item.quantityOnHand} max).');
      return;
    }
    setState(() {
      c.quantity += 1;
      _paidCtrl.text = _netTotal.toStringAsFixed(0);
    });
  }

  void _decrementQty(int idx) {
    setState(() {
      if (_cart[idx].quantity > 1) {
        _cart[idx].quantity -= 1;
      } else {
        _cart.removeAt(idx);
      }
      _paidCtrl.text = _netTotal.toStringAsFixed(0);
    });
  }

  void _removeCartItem(int idx) {
    setState(() {
      _cart.removeAt(idx);
      _paidCtrl.text = _netTotal.toStringAsFixed(0);
    });
  }

  void _clearCart() {
    if (_cart.isEmpty) return;
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Cart?'),
        content: const Text('Are you sure you want to remove all items from this cart?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    ).then((confirm) {
      if (confirm ?? false) {
        setState(() {
          _cart.clear();
          _discountCtrl.text = '0';
          _paidCtrl.text = '0';
        });
      }
    });
  }

  void _showToast(String msg) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(10),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Keyboard Shortcut Handler
  // ---------------------------------------------------------------------------

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.f1) {
        if (!_isCheckingOut) {
          _checkout();
        }
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f2) {
        if (_mobileTab != 0) setState(() => _mobileTab = 0);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f3) {
        _cycleCustomerType();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f4) {
        if (_mobileTab != 1) setState(() => _mobileTab = 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _discountFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f5) {
        if (_mobileTab != 1) setState(() => _mobileTab = 1);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _paidFocusNode.requestFocus();
        });
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f6) {
        _resetFormForNewSale();
        _showToast('Form refreshed for new sale.');
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f8) {
        _cyclePaymentMode();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.f9) {
        _clearCart();
        return KeyEventResult.handled;
      } else if (event.logicalKey == LogicalKeyboardKey.escape) {
        _handleExit();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _cycleCustomerType() {
    setState(() {
      if (_customerType == 'walk_in') {
        _customerType = 'student';
        _customerPhoneCtrl.clear();
      } else if (_customerType == 'student') {
        _customerType = 'staff';
        _customerNameCtrl.text = 'Staff Member';
        _customerPhoneCtrl.clear();
        _selectedStudentId = null;
      } else {
        _customerType = 'walk_in';
        _customerNameCtrl.text = 'Walk-in Customer';
        _customerPhoneCtrl.clear();
        _selectedStudentId = null;
      }
    });
  }

  void _setCustomerType(String type) {
    setState(() {
      _customerType = type;
      if (type == 'walk_in') {
        _customerNameCtrl.text = 'Walk-in Customer';
        _selectedStudentId = null;
      } else if (type == 'staff') {
        _customerNameCtrl.text = 'Staff Member';
        _selectedStudentId = null;
      }
    });
  }

  void _cyclePaymentMode() {
    setState(() {
      const modes = ['cash', 'bank', 'easypaisa', 'jazzcash'];
      final idx = modes.indexOf(_paymentMode);
      _paymentMode = modes[(idx + 1) % modes.length];
    });
  }

  void _handleExit() {
    if (_cart.isNotEmpty) {
      showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Exit POS Terminal?'),
          content: const Text('You have active items in cart. Exiting will discard this bill. Do you want to exit?'),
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
  // Checkout & Submit Sale
  // ---------------------------------------------------------------------------

  void _resetFormForNewSale() {
    setState(() {
      _isCheckingOut = false;
      _errorMessage = null;
      _cart.clear();
      _customerNameCtrl.text = 'Walk-in Customer';
      _customerPhoneCtrl.clear();
      _notesCtrl.clear();
      _discountCtrl.text = '0';
      _paidCtrl.text = '0';
      _paymentMode = 'cash';
      _customerType = 'walk_in';
      _selectedStudentId = null;
      _searchCtrl.clear();
      _itemSearch = '';
      _selectedCategoryId = null;
      _selectedBrandId = null;
      _inStockOnly = true;
      _mobileTab = 0;
      _generateInvoiceNumber();
    });
    ref.invalidate(allInventoryItemsProvider);
    ref.invalidate(inventoryItemsProvider);
    ref.invalidate(inventoryMovementsProvider);
    ref.invalidate(salesProvider);
    ref.invalidate(stockValuationProvider);
    ref.invalidate(lowStockAlertsProvider);
    ref.invalidate(dashboardProfitLossProvider);
  }

  Future<void> _checkout() async {
    if (_isCheckingOut) return;
    if (_cart.isEmpty) {
      _showToast('Cart is empty! Add items from the catalog to complete sale.');
      return;
    }

    final custName = _customerNameCtrl.text.trim();
    final custPhone = _customerPhoneCtrl.text.trim();

    if (_isUdharSale) {
      if (custName.isEmpty || custName.toLowerCase() == 'walk-in customer') {
        _showToast('Customer name is required for credit / udhaar sales (cannot be on Walk-in Customer)!');
        return;
      }
      if (custPhone.isEmpty) {
        _showToast('Customer phone number is required for credit / udhaar sales!');
        return;
      }
    } else {
      if (custName.isEmpty) {
        _showToast('Please enter customer name.');
        return;
      }
    }

    setState(() {
      _isCheckingOut = true;
      _errorMessage = null;
    });

    final currentUser = ref.read(authSessionNotifierProvider);
    final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
    final createdBy = currentUser?.id ?? 2;

    final itemsMapped = _cart.map((c) {
      return (
        itemId: c.item.id,
        quantity: c.quantity,
        unitCost: c.item.unitCost,
        unitPrice: Money.fromRupees(c.unitPriceRupees),
      );
    }).toList();

    final effectivePaymentMode = _cashPaid == 0
        ? 'credit'
        : (_isUdharSale ? 'partial_credit' : _paymentMode);

    final useCase = ref.read(recordSaleUseCaseProvider);
    final res = await useCase(
      userPermissions: userPermissions,
      saleNumber: _saleNumber,
      customerName: custName,
      customerPhone: custPhone.isEmpty ? null : custPhone,
      customerType: _customerType,
      studentId: _selectedStudentId,
      totalAmount: Money.fromRupees(_subtotal),
      discountAmount: Money.fromRupees(_discount),
      netAmount: Money.fromRupees(_netTotal),
      paidAmount: Money.fromRupees(_cashPaid),
      changeAmount: Money.fromRupees(_changeDue),
      paymentMode: effectivePaymentMode,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      items: itemsMapped,
      createdBy: createdBy,
    );

    if (!mounted) return;

    res.fold(
      onSuccess: (sale) async {
        _resetFormForNewSale();

        await showDialog<void>(
          context: context,
          builder: (_) => SaleReceiptDialog(sale: sale),
        );

        if (mounted) {
          _resetFormForNewSale();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _mainFocusNode.requestFocus();
          });
        }
      },
      onFailure: (f) {
        setState(() {
          _isCheckingOut = false;
          _errorMessage = f.message;
        });
        _showToast('Checkout Failed: ${f.message}');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _mainFocusNode.requestFocus();
        });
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
      child: Builder(builder: _buildPosWorkspace),
    );
  }

  Widget _buildPosWorkspace(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemsAsync = ref.watch(allInventoryItemsProvider);
    final categoriesAsync = ref.watch(inventoryCategoriesProvider);
    final brandsAsync = ref.watch(brandsProvider);

    // Cap OS text scaling for this dense screen only.
    final mq = MediaQuery.of(context);
    final cappedMq = mq.copyWith(
      textScaler: mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.15),
    );

    return MediaQuery(
      data: cappedMq,
      child: Focus(
        focusNode: _mainFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, outer) {
                final compact = outer.maxWidth < _phoneBreakpoint;

                return Column(
                  children: [
                    // 1. Top POS Header Bar
                    _buildTopHeader(isDark, compact),

                    // 2. Keyboard Shortcut Ribbon (hidden on phones: no F-keys)
                    if (!compact) _buildShortcutsRibbon(isDark),

                    // 3. Main area
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final narrow = w < _splitBreakpoint;

                          final picker = _buildItemPicker(
                            isDark: isDark,
                            compact: compact,
                            itemsAsync: itemsAsync,
                            categoriesAsync: categoriesAsync,
                            brandsAsync: brandsAsync,
                          );

                          if (narrow) {
                            return Column(
                              children: [
                                _buildPaneSwitcher(isDark),
                                Expanded(
                                  child: _mobileTab == 0
                                      ? picker
                                      : _buildBillingRegister(isDark),
                                ),
                              ],
                            );
                          }

                          // Register grows a little on very large screens.
                          final maxReg = w >= 1500 ? 560.0 : 480.0;
                          final registerWidth =
                              (w * 0.38).clamp(360.0, maxReg).toDouble();

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: picker),
                              Container(
                                  width: 1.5,
                                  color: isDark ? Colors.white12 : Colors.black12),
                              SizedBox(
                                  width: registerWidth,
                                  child: _buildBillingRegister(isDark)),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Narrow-layout pane switcher (Items / Cart)
  // ---------------------------------------------------------------------------

  Widget _buildPaneSwitcher(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: isDark ? const Color(0xFF161F30) : Colors.white,
      child: Row(
        children: [
          Expanded(child: _paneButton(0, Icons.grid_view_rounded, 'Items', isDark)),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: _paneButton(
              1,
              Icons.shopping_cart_outlined,
              'Cart (${_cart.length}) • ${Money.fromRupees(_netTotal).format()}',
              isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _paneButton(int index, IconData icon, String label, bool isDark) {
    final selected = _mobileTab == index;
    final fg = selected ? Colors.white : (isDark ? Colors.white70 : Colors.black87);
    return InkWell(
      onTap: () => setState(() => _mobileTab = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Top Header Bar
  // ---------------------------------------------------------------------------

  Widget _buildTopHeader(bool isDark, bool compact) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: 6),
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < _headerBreakpoint;
          final brand = _buildHeaderBrand(isDark, compact);

          if (compact) {
            // Phone: brand on the left, icon-only actions on the right,
            // invoice number in a second line.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: brand),
                    _headerIconButton(
                      Icons.refresh,
                      'New Sale',
                      Colors.teal.shade700,
                      () {
                        _resetFormForNewSale();
                        _showToast('Form refreshed for new sale.');
                      },
                    ),
                    const SizedBox(width: 6),
                    _headerIconButton(Icons.close, 'Exit', Colors.red, _handleExit),
                  ],
                ),
                const SizedBox(height: 4),
                _buildHeaderBadges(isDark, compact: true),
              ],
            );
          }

          final actions = _buildHeaderActions(isDark, stacked);

          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                brand,
                const SizedBox(height: 6),
                actions,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(flex: 4, child: brand),
              const SizedBox(width: 10),
              Flexible(flex: 7, child: actions),
            ],
          );
        },
      ),
    );
  }

  Widget _headerIconButton(IconData icon, String tooltip, Color color, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.5)),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }

  Widget _buildHeaderBrand(bool isDark, bool compact) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Icon(Icons.point_of_sale, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      compact ? 'POS Counter' : 'ClassKhata POS Counter',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                        color: isDark ? Colors.white : AppColors.heading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.green.shade600, width: 0.8),
                    ),
                    child: Text(
                      'ONLINE',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ),
                ],
              ),
              if (!compact)
                Text(
                  'Retail Billing & Store Checkout',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white60 : Colors.black54),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Invoice / clock / cashier badges (shared by phone + larger layouts).
  Widget _buildHeaderBadges(bool isDark, {required bool compact}) {
    final currentUser = ref.watch(authSessionNotifierProvider);
    final timeStr = DateFormat('dd MMM • hh:mm a').format(_currentTime);
    final badgeBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);

    final widgets = <Widget>[
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.accent.withOpacity(0.1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.accent.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_outlined, size: 13, color: AppColors.accent),
            const SizedBox(width: 4),
            Text(
              _saleNumber,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.accent),
            ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.access_time, size: 13, color: Colors.grey),
            const SizedBox(width: 4),
            Text(
              timeStr,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_pin, size: 14, color: AppColors.accent),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                currentUser?.name ?? 'Admin Cashier',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
      ),
    ];

    if (compact) {
      // Phone: horizontally scrollable badge strip, never overflows.
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final w in widgets) ...[w, const SizedBox(width: 6)],
          ],
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: widgets,
    );
  }

  Widget _buildHeaderActions(bool isDark, bool stacked) {
    return Wrap(
      alignment: stacked ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        _buildHeaderBadges(isDark, compact: false),

        // New Sale Button
        ElevatedButton.icon(
          icon: const Icon(Icons.refresh, size: 14),
          label: const Text('New Sale [F6]', style: TextStyle(fontSize: 11)),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal.shade700,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () {
            _resetFormForNewSale();
            _showToast('Form refreshed for new sale.');
          },
        ),

        // Exit Button
        OutlinedButton.icon(
          icon: const Icon(Icons.close, size: 14),
          label: const Text('Exit [ESC]', style: TextStyle(fontSize: 11)),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.red,
            side: BorderSide(color: Colors.red.withOpacity(0.5)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: _handleExit,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Keyboard Shortcut Ribbon (horizontally scrollable)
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
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: Colors.grey),
            ),
            _shortcutChip('F1', 'Checkout & Print', Colors.green),
            _shortcutChip('F2', 'Search Item', AppColors.accent),
            _shortcutChip('F3', 'Customer Type', Colors.purple),
            _shortcutChip('F4', 'Discount', Colors.amber.shade800),
            _shortcutChip('F5', 'Cash Received', Colors.teal),
            _shortcutChip('F6', 'New Sale [Reset]', Colors.teal.shade800),
            _shortcutChip('F8', 'Payment Mode', Colors.indigo),
            _shortcutChip('F9', 'Clear Cart', Colors.red),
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
  // LEFT: Item Picker / Catalog Grid
  // ---------------------------------------------------------------------------

  Widget _buildItemPicker({
    required bool isDark,
    required bool compact,
    required AsyncValue<List<InventoryItem>> itemsAsync,
    required AsyncValue<List<InventoryCategory>> categoriesAsync,
    required AsyncValue<List<Brand>> brandsAsync,
  }) {
    final fieldFill = isDark ? const Color(0xFF1E293B) : Colors.white;

    return LayoutBuilder(
      builder: (context, c) {
        final inner = c.maxWidth - 20; // minus horizontal padding
        final stackFilters = inner < 520;

        final searchW = stackFilters ? inner : 260.0;
        final brandW = stackFilters ? (inner - 8) * 0.5 : 170.0;

        // Grid tuning per width: phones get 2 columns.
        final maxExtent = inner < 420 ? 170.0 : (inner < 700 ? 190.0 : 210.0);
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final cardHeight = 140.0 * (textScale < 1.0 ? 1.0 : textScale);

        return Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Search Input [F2]
                  SizedBox(
                    width: searchW,
                    child: TextField(
                      controller: _searchCtrl,
                      focusNode: _searchFocusNode,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: compact
                            ? 'Search product or code...'
                            : 'Search product or code... [F2]',
                        hintStyle: const TextStyle(fontSize: 12),
                        prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.accent),
                        suffixIcon: _itemSearch.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 14),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _itemSearch = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: fieldFill,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                        ),
                      ),
                      onChanged: (val) => setState(() => _itemSearch = val.toLowerCase().trim()),
                    ),
                  ),

                  // Brand Filter
                  brandsAsync.when(
                    data: (brands) => SizedBox(
                      width: brandW,
                      child: DropdownButtonFormField<int?>(
                        isExpanded: true,
                        value: _selectedBrandId,
                        decoration: InputDecoration(
                          labelText: 'Brand',
                          filled: true,
                          fillColor: fieldFill,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('All Brands', style: TextStyle(fontSize: 12)),
                          ),
                          ...brands.map(
                            (b) => DropdownMenuItem<int?>(
                              value: b.id,
                              child: Text(
                                b.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                        onChanged: (id) => setState(() => _selectedBrandId = id),
                      ),
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),

                  // Available Stock Only Toggle
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    avatar: Icon(
                      _inStockOnly ? Icons.check_circle : Icons.inventory_2_outlined,
                      size: 14,
                      color: _inStockOnly ? Colors.green.shade800 : Colors.grey,
                    ),
                    label: Text(
                      _inStockOnly
                          ? (stackFilters ? 'In Stock' : 'Available Stock Only')
                          : (stackFilters ? 'All Items' : 'Show All Items'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: _inStockOnly ? FontWeight.bold : FontWeight.normal,
                        color: _inStockOnly ? Colors.green.shade900 : null,
                      ),
                    ),
                    selected: _inStockOnly,
                    selectedColor: Colors.green.shade100,
                    onSelected: (val) => setState(() => _inStockOnly = val),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Categories Horizontal Chips
              categoriesAsync.when(
                data: (categories) {
                  return SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        ChoiceChip(
                          label: const Text('All Products'),
                          selected: _selectedCategoryId == null,
                          onSelected: (val) => setState(() => _selectedCategoryId = null),
                        ),
                        const SizedBox(width: 6),
                        ...categories.map((cat) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat.name),
                              selected: _selectedCategoryId == cat.id,
                              onSelected: (val) =>
                                  setState(() => _selectedCategoryId = val ? cat.id : null),
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 8),

              // Product Grid
              Expanded(
                child: itemsAsync.when(
                  data: (items) {
                    final filtered = items.where((it) {
                      if (_inStockOnly && it.quantityOnHand <= 0) return false;
                      if (_selectedCategoryId != null && it.categoryId != _selectedCategoryId) {
                        return false;
                      }
                      if (_selectedBrandId != null && it.brandId != _selectedBrandId) {
                        return false;
                      }
                      if (_itemSearch.isNotEmpty) {
                        final nameMatch = it.name.toLowerCase().contains(_itemSearch);
                        final codeMatch = it.itemCode != null &&
                            it.itemCode!.toLowerCase().contains(_itemSearch);
                        if (!nameMatch && !codeMatch) return false;
                      }
                      return true;
                    }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.inventory_2_outlined,
                                  size: 54, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              Text(
                                _inStockOnly
                                    ? 'No products currently in stock.\nRecord a purchase from a supplier first or uncheck "Available Stock Only".'
                                    : 'No products matching search criteria.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return GridView.builder(
                      itemCount: filtered.length,
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: maxExtent,
                        mainAxisExtent: cardHeight,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                      ),
                      itemBuilder: (ctx, idx) => _buildProductCard(filtered[idx], isDark),
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error loading catalog: $e')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProductCard(InventoryItem it, bool isDark) {
    final isLow = it.isLowStock;
    final isOut = it.quantityOnHand <= 0;

    final badgeBg = isOut
        ? Colors.red.shade50
        : (isLow ? Colors.amber.shade50 : Colors.green.shade50);
    final badgeBorder = isOut
        ? Colors.red.shade300
        : (isLow ? Colors.amber.shade300 : Colors.green.shade300);
    final badgeFg = isOut
        ? Colors.red.shade800
        : (isLow ? Colors.amber.shade900 : Colors.green.shade800);

    return InkWell(
      onTap: isOut ? null : () => _addToCart(it),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isOut
                ? Colors.red.withOpacity(0.3)
                : (isLow
                    ? Colors.amber.withOpacity(0.4)
                    : (isDark ? Colors.white12 : Colors.black12)),
            width: isLow ? 1.5 : 1.0,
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
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (it.itemCode != null && it.itemCode!.isNotEmpty)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        it.itemCode!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 9.5, fontWeight: FontWeight.bold, color: AppColors.accent),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                if (it.brandName != null && it.brandName!.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      it.brandName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 9.5, color: Colors.grey, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),

            Expanded(
              child: Text(
                it.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 4),

            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Price', style: TextStyle(fontSize: 9.5, color: Colors.grey)),
                        Text(
                          it.sellingPrice.format(),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: badgeBorder, width: 0.8),
                    ),
                    child: Text(
                      isOut ? 'Out of Stock' : '${it.quantityOnHand} ${it.unit}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // RIGHT: POS Register Bill & Checkout Drawer
  // ---------------------------------------------------------------------------

  Widget _buildBillingRegister(bool isDark) {
    final customerSection = _buildCustomerSection(isDark);
    final cartHeader = _buildCartHeader(isDark);
    final summary = _buildSummaryBox(isDark);
    final errorText = _errorMessage == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 10.5, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          );
    final actions = _buildCheckoutActions();

    return Container(
      color: isDark ? const Color(0xFF161F30) : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tight = constraints.maxHeight < _tightHeight;

          if (tight) {
            // Short window / phone: everything scrolls, but the checkout
            // buttons stay pinned at the bottom so they're always reachable.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        customerSection,
                        const SizedBox(height: 6),
                        cartHeader,
                        _buildCartList(shrink: true),
                        const SizedBox(height: 6),
                        summary,
                        const SizedBox(height: 6),
                        errorText,
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                actions,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              customerSection,
              const SizedBox(height: 6),
              cartHeader,
              Expanded(child: _buildCartList()),
              const SizedBox(height: 6),
              summary,
              const SizedBox(height: 6),
              errorText,
              actions,
            ],
          );
        },
      ),
    );
  }

  // ----- Customer section -----

  Widget _buildCustomerSection(bool isDark) {
    final studentsAsync = ref.watch(allStudentsProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.person_outline, size: 15, color: AppColors.accent),
              SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Customer Details [F3]',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _typeChip('walk_in', 'Walk-in', Icons.directions_walk),
              _typeChip('student', 'Student', Icons.school_outlined),
              _typeChip('staff', 'Staff', Icons.badge_outlined),
            ],
          ),
          const SizedBox(height: 8),

          if (_customerType == 'student')
            studentsAsync.when(
              data: (students) => DropdownButtonFormField<int?>(
                isExpanded: true,
                value: _selectedStudentId,
                decoration: const InputDecoration(
                  labelText: 'Select Enrolled Student',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  border: OutlineInputBorder(),
                ),
                items: students
                    .map((s) => DropdownMenuItem<int?>(
                          value: s.id,
                          child: Text(
                            '${s.name} (${s.rollNumber})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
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
              error: (e, _) => Text('Error: $e'),
            )
          else
            LayoutBuilder(
              builder: (context, c) {
                final nameField = TextField(
                  controller: _customerNameCtrl,
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'Customer Name',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                );
                final phoneField = TextField(
                  controller: _customerPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                );

                // Very narrow register: stack name + phone vertically.
                if (c.maxWidth < 300) {
                  return Column(
                    children: [
                      nameField,
                      const SizedBox(height: 6),
                      phoneField,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: nameField),
                    const SizedBox(width: 6),
                    Expanded(flex: 2, child: phoneField),
                  ],
                );
              },
            ),

          if (_isUdharSale) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.red.shade300, width: 0.8),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 13, color: Colors.red.shade700),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Udhaar / Credit Sale: Name & Phone required!',
                      style: TextStyle(
                          fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _typeChip(String value, String label, IconData icon) {
    final selected = _customerType == value;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: Icon(icon, size: 14),
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      onSelected: (_) => _setCustomerType(value),
    );
  }

  // ----- Cart header & list -----

  Widget _buildCartHeader(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Item Description (${_cart.length})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5),
            ),
          ),
          const Text('Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 10.5)),
          const SizedBox(width: 30),
        ],
      ),
    );
  }

  /// [shrink] = true: list sizes to its content (used inside a scroll view).
  Widget _buildCartList({bool shrink = false}) {
    if (_cart.isEmpty) {
      final empty = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 28, color: Colors.grey.shade400),
          const SizedBox(height: 4),
          const Text(
            'Cart is empty.\nTap items from the catalog to add them.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      );
      if (shrink) {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Center(child: empty));
      }
      return Center(child: SingleChildScrollView(child: empty));
    }

    return ListView.separated(
      shrinkWrap: shrink,
      physics: shrink ? const NeverScrollableScrollPhysics() : null,
      itemCount: _cart.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (ctx, idx) {
        final c = _cart[idx];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        _qtyButton(Icons.remove, () => _decrementQty(idx)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '${c.quantity}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                        _qtyButton(Icons.add, () => _incrementQty(idx)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '× ${Money.fromRupees(c.unitPriceRupees).format()}'
                            '${c.item.itemCode != null ? '  •  ${c.item.itemCode}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: Colors.grey),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    Money.fromRupees(c.lineTotal).format(),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.accent),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 17, color: Colors.red),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: 'Remove',
                onPressed: () => _removeCartItem(idx),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.all(5), // bigger touch target on phones
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Icon(icon, size: 14),
      ),
    );
  }

  // ----- Settlement summary -----

  Widget _buildSummaryBox(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Subtotal:',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(Money.fromRupees(_subtotal).format(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text('Discount [F4]:', style: TextStyle(fontSize: 11.5)),
              ),
              _numberField(_discountCtrl, _discountFocusNode),
            ],
          ),
          const Divider(height: 14),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.accent, width: 1.1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'NET PAYABLE:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 0.3),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Money.fromRupees(_netTotal).format(),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          Row(
            children: [
              const Text('Payment Mode [F8]:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  value: _paymentMode,
                  isDense: true,
                  isExpanded: true,
                  alignment: AlignmentDirectional.centerEnd,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                        value: 'cash',
                        child: Text('💵 Hand Cash',
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11))),
                    DropdownMenuItem(
                        value: 'bank',
                        child: Text('🏦 Bank Transfer',
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11))),
                    DropdownMenuItem(
                        value: 'easypaisa',
                        child: Text('📱 EasyPaisa',
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11))),
                    DropdownMenuItem(
                        value: 'jazzcash',
                        child: Text('📱 JazzCash',
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11))),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _paymentMode = val);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text('Cash Given [F5]:', style: TextStyle(fontSize: 11.5)),
              ),
              _numberField(_paidCtrl, _paidFocusNode, onChanged: (_) => setState(() {})),
            ],
          ),
          const SizedBox(height: 6),

          Row(
            children: [
              _presetButton('Full Paid',
                  () => setState(() => _paidCtrl.text = _netTotal.toStringAsFixed(0))),
              const SizedBox(width: 4),
              _presetButton('Half (50%)',
                  () => setState(() => _paidCtrl.text = (_netTotal / 2).toStringAsFixed(0))),
              const SizedBox(width: 4),
              _presetButton('Udhar (0 Paid)', () => setState(() => _paidCtrl.text = '0'),
                  danger: true),
            ],
          ),

          if (_isUdharSale) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: Colors.red.shade300, width: 1.0),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.red),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _cashPaid == 0 ? 'FULL UDHAAR:' : 'UDHAAR DUE:',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.red.shade900),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Money.fromRupees(_balanceDue).format(),
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w900, color: Colors.red.shade900),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_changeDue > 0) ...[
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Change Due:',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      Money.fromRupees(_changeDue).format(),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _numberField(
    TextEditingController controller,
    FocusNode focusNode, {
    ValueChanged<String>? onChanged,
  }) {
    return SizedBox(
      width: 100,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        textAlign: TextAlign.right,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        onChanged: onChanged,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _presetButton(String label, VoidCallback onPressed, {bool danger = false}) {
    return Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: danger ? Colors.red.shade700 : null,
          side: danger ? BorderSide(color: Colors.red.shade300) : null,
        ),
        onPressed: onPressed,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  // ----- Checkout buttons -----

  Widget _buildCheckoutActions() {
    return Row(
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.delete_sweep, size: 15),
          label: const Text('Clear [F9]', style: TextStyle(fontSize: 11)),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.red,
            side: const BorderSide(color: Colors.red),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            minimumSize: Size.zero,
          ),
          onPressed: _clearCart,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            onPressed: _isCheckingOut ? null : _checkout,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _isCheckingOut
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_outline, size: 17),
                  const SizedBox(width: 6),
                  Text(
                    _isCheckingOut ? 'PROCESSING SALE...' : 'CHECKOUT & PRINT [F1]',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.3),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}