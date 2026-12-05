/// Help, Training & Keyboard Shortcuts Center.
///
/// Provides:
/// 1. Live Interactive Shortcut Key Tester & Practice Challenge
/// 2. Searchable & Filterable Shortcuts Catalog (Global, POS Counter, Purchase Order)
/// 3. Step-by-Step Training Workflows for Fees/Family, Payroll, Inventory/Store & Day Closing
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme/app_theme.dart';

enum ShortcutScope { all, global, pos, purchase }

class ShortcutEntry {
  const ShortcutEntry({
    required this.keys,
    required this.action,
    required this.description,
    required this.scope,
    required this.matchKeyLabel,
    this.requiresCtrl = false,
  });

  final String keys;
  final String action;
  final String description;
  final ShortcutScope scope;
  final String matchKeyLabel;
  final bool requiresCtrl;

  String get scopeLabel => switch (scope) {
        ShortcutScope.global => 'Global App',
        ShortcutScope.pos => 'POS Counter',
        ShortcutScope.purchase => 'Purchase Screen',
        ShortcutScope.all => 'All',
      };
}

class HelpShortcutsPage extends StatefulWidget {
  const HelpShortcutsPage({super.key});

  static const List<ShortcutEntry> catalog = [
    // Global App Shell shortcuts
    ShortcutEntry(
      keys: 'Ctrl + K',
      action: 'Global Search Palette',
      description: 'Jump directly to any student, staff member, inventory item, voucher, or receipt.',
      scope: ShortcutScope.global,
      matchKeyLabel: 'K',
      requiresCtrl: true,
    ),
    ShortcutEntry(
      keys: 'Ctrl + N',
      action: 'Register New Student',
      description: 'Opens the student admission form immediately (requires Students Edit permission).',
      scope: ShortcutScope.global,
      matchKeyLabel: 'N',
      requiresCtrl: true,
    ),
    ShortcutEntry(
      keys: 'Ctrl + F',
      action: 'Quick Fee Collection Wizard',
      description: 'Launch Single Student or Family (Siblings) FIFO fee collection wizard.',
      scope: ShortcutScope.global,
      matchKeyLabel: 'F',
      requiresCtrl: true,
    ),
    ShortcutEntry(
      keys: 'Ctrl + B',
      action: 'Instant Database Backup',
      description: 'Creates an immediate manual backup snapshot (requires Backup Create permission).',
      scope: ShortcutScope.global,
      matchKeyLabel: 'B',
      requiresCtrl: true,
    ),
    ShortcutEntry(
      keys: 'F1',
      action: 'Help & Shortcuts Training Center',
      description: 'Opens this training & keyboard shortcuts reference page.',
      scope: ShortcutScope.global,
      matchKeyLabel: 'F1',
    ),
    ShortcutEntry(
      keys: 'F5',
      action: 'Open POS Sale Counter (from Inventory)',
      description: 'While viewing Inventory & Store Management, launches the full-screen POS register.',
      scope: ShortcutScope.global,
      matchKeyLabel: 'F5',
    ),

    // POS Sale Counter shortcuts
    ShortcutEntry(
      keys: 'F1',
      action: 'Complete Checkout & Print Receipt',
      description: 'Submits cart sale, deducts stock, logs Cash Book inflow, and opens receipt dialog.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F1',
    ),
    ShortcutEntry(
      keys: 'F2',
      action: 'Focus Item Search Bar',
      description: 'Switches to Items catalog and places cursor in search box for barcode/typing.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F2',
    ),
    ShortcutEntry(
      keys: 'F3',
      action: 'Cycle Customer Type',
      description: 'Switches billing party between Walk-in Customer, Registered Student, and Staff.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F3',
    ),
    ShortcutEntry(
      keys: 'F4',
      action: 'Focus Discount Input',
      description: 'Moves cursor directly to the bill discount field in the right register pane.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F4',
    ),
    ShortcutEntry(
      keys: 'F5',
      action: 'Focus Paid / Cash Tendered Field',
      description: 'Jumps to Amount Received to calculate Change Due or customer Udhar balance.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F5',
    ),
    ShortcutEntry(
      keys: 'F6',
      action: 'New Sale / Reset POS Form',
      description: 'Generates a fresh POS invoice number and clears all temporary inputs.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F6',
    ),
    ShortcutEntry(
      keys: 'F8',
      action: 'Cycle Payment Mode',
      description: 'Rotates between Cash, Bank Transfer, EasyPaisa, and JazzCash.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F8',
    ),
    ShortcutEntry(
      keys: 'F9',
      action: 'Clear Cart',
      description: 'Prompts confirmation and empties all items from the current POS cart.',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'F9',
    ),
    ShortcutEntry(
      keys: 'ESC',
      action: 'Exit POS Counter',
      description: 'Closes the POS terminal (asks before discarding if cart is non-empty).',
      scope: ShortcutScope.pos,
      matchKeyLabel: 'ESC',
    ),

    // Purchase Order Screen shortcuts
    ShortcutEntry(
      keys: 'F1',
      action: 'Save Purchase Bill & Stock In',
      description: 'Auto-adds active line item, increases stock, updates Supplier Khata & Cash Book.',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'F1',
    ),
    ShortcutEntry(
      keys: 'F2',
      action: 'Focus Stock Item Search',
      description: 'Places cursor in catalog search to pick wholesale stationery/books.',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'F2',
    ),
    ShortcutEntry(
      keys: 'F4',
      action: 'Focus Amount Paid Now',
      description: 'Jumps to supplier settlement input; remainder posts to Supplier Udhar.',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'F4',
    ),
    ShortcutEntry(
      keys: 'F5',
      action: 'Focus Supplier Invoice #',
      description: 'Jumps to wholesale supplier bill / reference number field.',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'F5',
    ),
    ShortcutEntry(
      keys: 'F8',
      action: 'Cycle Purchase Payment Mode',
      description: 'Rotates settlement mode between Hand Cash, Bank, JazzCash, and EasyPaisa.',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'F8',
    ),
    ShortcutEntry(
      keys: 'ESC',
      action: 'Exit Purchase Terminal',
      description: 'Returns to Inventory (confirms before discarding unsaved bill lines).',
      scope: ShortcutScope.purchase,
      matchKeyLabel: 'ESC',
    ),
  ];

  @override
  State<HelpShortcutsPage> createState() => _HelpShortcutsPageState();
}

class _HelpShortcutsPageState extends State<HelpShortcutsPage> {
  final _searchCtrl = TextEditingController();
  final _testerFocusNode = FocusNode();

  ShortcutScope _selectedScope = ShortcutScope.all;
  String? _lastPressedCombo;
  List<ShortcutEntry> _matchedShortcuts = const [];
  final Set<String> _practicedCombos = {};

  static const List<({String combo, String prompt})> _drills = [
    (combo: 'F2', prompt: 'Jump to item/catalog search (F2)'),
    (combo: 'F4', prompt: 'Jump to discount / paid amount (F4)'),
    (combo: 'F8', prompt: 'Rotate payment mode (F8)'),
    (combo: 'Ctrl + K', prompt: 'Global Search trigger (Ctrl+K)'),
    (combo: 'ESC', prompt: 'Exit modal / terminal screen (ESC)'),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _testerFocusNode.dispose();
    super.dispose();
  }

  String _normalizeKeyLabel(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.escape) return 'ESC';
    if (key == LogicalKeyboardKey.f1) return 'F1';
    if (key == LogicalKeyboardKey.f2) return 'F2';
    if (key == LogicalKeyboardKey.f3) return 'F3';
    if (key == LogicalKeyboardKey.f4) return 'F4';
    if (key == LogicalKeyboardKey.f5) return 'F5';
    if (key == LogicalKeyboardKey.f6) return 'F6';
    if (key == LogicalKeyboardKey.f7) return 'F7';
    if (key == LogicalKeyboardKey.f8) return 'F8';
    if (key == LogicalKeyboardKey.f9) return 'F9';
    if (key == LogicalKeyboardKey.f10) return 'F10';
    if (key == LogicalKeyboardKey.f11) return 'F11';
    if (key == LogicalKeyboardKey.f12) return 'F12';
    return key.keyLabel.toUpperCase();
  }

  bool _isModifierKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight;
  }

  void _recordShortcutPress(String label, {required bool hasCtrl}) {
    final combo = hasCtrl ? 'Ctrl + $label' : label;
    final matches = HelpShortcutsPage.catalog.where((entry) {
      return entry.matchKeyLabel == label && entry.requiresCtrl == hasCtrl;
    }).toList();

    setState(() {
      _lastPressedCombo = combo;
      _matchedShortcuts = matches;
      _practicedCombos.add(combo);
    });
  }

  KeyEventResult _onTesterKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_isModifierKey(event.logicalKey)) return KeyEventResult.handled;

    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final hasCtrl = pressed.contains(LogicalKeyboardKey.controlLeft) ||
        pressed.contains(LogicalKeyboardKey.controlRight) ||
        pressed.contains(LogicalKeyboardKey.metaLeft) ||
        pressed.contains(LogicalKeyboardKey.metaRight);

    final label = _normalizeKeyLabel(event.logicalKey);
    if (label.isEmpty) return KeyEventResult.ignored;

    _recordShortcutPress(label, hasCtrl: hasCtrl);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = AppColors.headingCol(context);
    final mutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;
    final borderColor = AppColors.borderCol(context);

    final q = _searchCtrl.text.trim().toLowerCase();
    final filteredCatalog = HelpShortcutsPage.catalog.where((entry) {
      if (_selectedScope != ShortcutScope.all && entry.scope != _selectedScope) {
        return false;
      }
      if (q.isEmpty) return true;
      return entry.keys.toLowerCase().contains(q) ||
          entry.action.toLowerCase().contains(q) ||
          entry.description.toLowerCase().contains(q) ||
          entry.scopeLabel.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.keyboard_alt_outlined, color: AppColors.accent, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Help & Keyboard Shortcuts Training',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: headingColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Interactive keyboard training and module workflows specific to ClassKhata Desktop.',
                      style: TextStyle(fontSize: 13, color: mutedColor),
                    ),
                  ],
                ),
                SizedBox(
                  width: 320,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search shortcut (e.g. F2, Ctrl+F, Udhar, Fee)...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Interactive Key Tester + Practice Drills
            _buildInteractiveTrainerCard(context, isDark, headingColor, mutedColor, borderColor),
            const SizedBox(height: 20),

            // Scope Filter + Catalog Grid
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'Keyboard Shortcuts Directory (${filteredCatalog.length})',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: headingColor),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All Scopes'),
                      selected: _selectedScope == ShortcutScope.all,
                      onSelected: (_) => setState(() => _selectedScope = ShortcutScope.all),
                    ),
                    ChoiceChip(
                      label: const Text('Global App'),
                      selected: _selectedScope == ShortcutScope.global,
                      onSelected: (_) => setState(() => _selectedScope = ShortcutScope.global),
                    ),
                    ChoiceChip(
                      label: const Text('POS Sale Counter'),
                      selected: _selectedScope == ShortcutScope.pos,
                      onSelected: (_) => setState(() => _selectedScope = ShortcutScope.pos),
                    ),
                    ChoiceChip(
                      label: const Text('Purchase Screen'),
                      selected: _selectedScope == ShortcutScope.purchase,
                      onSelected: (_) => setState(() => _selectedScope = ShortcutScope.purchase),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (filteredCatalog.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.cardBg(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: const Center(
                  child: Text('No shortcuts matched your filter.', style: TextStyle(color: AppColors.textMuted)),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final crossCount = constraints.maxWidth >= 980 ? 3 : (constraints.maxWidth >= 620 ? 2 : 1);
                  const spacing = 12.0;
                  final cardWidth = (constraints.maxWidth - (spacing * (crossCount - 1))) / crossCount;

                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: filteredCatalog.map((entry) {
                      final isHighlighted = _matchedShortcuts.contains(entry);
                      return SizedBox(
                        width: cardWidth,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isHighlighted
                                ? AppColors.accent.withValues(alpha: 0.08)
                                : AppColors.cardBg(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isHighlighted ? AppColors.accent : borderColor,
                              width: isHighlighted ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _KeyCapBadge(label: entry.keys),
                                  _ScopeBadge(scope: entry.scope),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                entry.action,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: headingColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                entry.description,
                                style: TextStyle(fontSize: 12, color: mutedColor, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),

            const SizedBox(height: 28),
            Text(
              'Module Workflow Training Guides (Standard Operating Procedures)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: headingColor),
            ),
            const SizedBox(height: 12),

            _buildWorkflowGuides(context, headingColor, mutedColor, borderColor),
          ],
        ),
      ),
    );
  }

  Widget _buildInteractiveTrainerCard(
    BuildContext context,
    bool isDark,
    Color headingColor,
    Color mutedColor,
    Color borderColor,
  ) {
    final drillsCompleted = _drills.where((d) => _practicedCombos.contains(d.combo)).length;

    return Focus(
      focusNode: _testerFocusNode,
      onKeyEvent: _onTesterKeyEvent,
      child: GestureDetector(
        onTap: () => _testerFocusNode.requestFocus(),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _testerFocusNode.hasFocus ? AppColors.accent : borderColor,
              width: _testerFocusNode.hasFocus ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.touch_app_outlined, color: AppColors.accent, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Interactive Shortcut Practice Zone',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: headingColor),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.center_focus_strong, size: 15),
                    label: Text(_testerFocusNode.hasFocus ? 'Listening for Keys...' : 'Click to Practice Keys'),
                    onPressed: () {
                      _testerFocusNode.requestFocus();
                      setState(() {});
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Click this box and press any shortcut key (F1–F9, ESC, Ctrl+K/N/F/B) — or tap a drill chip below — to preview its live action.',
                style: TextStyle(fontSize: 12.5, color: mutedColor),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.subCardBg(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: _lastPressedCombo == null
                    ? Text(
                        'No shortcut tested yet. Try pressing F2, F4, F8, or Ctrl+K.',
                        style: TextStyle(fontSize: 13, color: mutedColor, fontStyle: FontStyle.italic),
                      )
                    : Row(
                        children: [
                          _KeyCapBadge(label: _lastPressedCombo!),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _matchedShortcuts.isEmpty
                                ? Text(
                                    'Not assigned to a ClassKhata shortcut.',
                                    style: TextStyle(fontSize: 13, color: mutedColor),
                                  )
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: _matchedShortcuts.map((m) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 2),
                                        child: Text(
                                          '[${m.scopeLabel}] ${m.action} — ${m.description}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: headingColor,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                'Training Checklist ($drillsCompleted / ${_drills.length} practiced):',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mutedColor),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _drills.map((d) {
                  final done = _practicedCombos.contains(d.combo);
                  return ActionChip(
                    avatar: Icon(
                      done ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 16,
                      color: done ? AppColors.paid : mutedColor,
                    ),
                    label: Text(d.prompt, style: const TextStyle(fontSize: 12)),
                    backgroundColor: done ? AppColors.paidBg : null,
                    onPressed: () {
                      final hasCtrl = d.combo.startsWith('Ctrl + ');
                      final key = hasCtrl ? d.combo.replaceFirst('Ctrl + ', '') : d.combo;
                      _recordShortcutPress(key, hasCtrl: hasCtrl);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkflowGuides(
    BuildContext context,
    Color headingColor,
    Color mutedColor,
    Color borderColor,
  ) {
    final guides = [
      (
        icon: Icons.family_restroom,
        color: AppColors.accent,
        title: '1. Fee Management & Family (Siblings) Collection',
        steps: [
          'Academic Setup: Ensure every student belongs to an active Class & Section (Batch) with an assigned monthly fee.',
          'Family Linking: Assign siblings to the same Family Code / Guardian Profile in Students.',
          'Voucher Generation: Generate monthly fee vouchers from Fees -> Monthly Vouchers; unpaid balances roll forward once accurately.',
          'Collect Single or Family Fee (Ctrl+F): Switch between Single Student and Family (Siblings) mode. A lump-sum Family payment allocates FIFO across oldest sibling bills and prints per-child QR receipts.',
          'Student Fee Card: Open any student card to verify real 12-month PAID / PARTIAL / OVERDUE history and print their official ledger.',
        ],
      ),
      (
        icon: Icons.badge_outlined,
        color: Colors.teal,
        title: '2. Staff Onboarding & Monthly Payroll',
        steps: [
          'Add Staff & Salary Structure: Choose Fixed Monthly Salary, Per Class / Lecture Basis, or Hourly Rate, plus Allowances & Deductions.',
          'Joining Dossier: Print the 2-Page Registration Dossier & Service Agreement directly from Staff Directory.',
          'Advances: Record staff advances under Salary Advances; the system tracks Issued, Recovered, and Remaining balances.',
          'Monthly Run & Disbursement: Generate monthly payroll runs (up to 20% base salary auto-recovers active advances safely), pay staff (posting atomic Cash Book outflows), and print official A4 Payslips.',
        ],
      ),
      (
        icon: Icons.storefront_outlined,
        color: Colors.indigo,
        title: '3. Books, Uniforms & Stationery Store (POS & Khata)',
        steps: [
          'Catalog & Pricing: Add items in Master Catalog with Cost Price, Selling Price, Category, Brand, and Low-Stock Alert threshold.',
          'Wholesale Purchases (/inventory/purchase): Record supplier bills; Stock In increases quantities immediately and unpaid balance posts to Supplier Udhar (F1 Save, F4 Paid, F5 Invoice #, F8 Payment Mode).',
          'Supplier Payments: Paying a supplier updates both the Supplier Ledger and marks oldest unpaid purchase bills as Paid (FIFO).',
          'POS Counter (/inventory/pos): Use F2 Search, F3 Customer/Student/Staff, F4 Discount, F5 Cash Tendered, F8 Mode, and F1 Checkout. Change Due never inflates Cash Book revenue, and Student/Customer Udhar is tracked cleanly.',
        ],
      ),
      (
        icon: Icons.verified_user_outlined,
        color: Colors.orange.shade800,
        title: '4. End-of-Day Closing, Audit Log & Encrypted Backups',
        steps: [
          'Day Closing (Dashboard / Finance): Reconciles Hand Cash Fees + Cash Store Sales + Udhar Recoveries minus Cash Expenses, Paid Salaries & Supplier Payments.',
          'Audit Integrity & Reports: Verify SHA-256 hash chain in Reports -> Audit Log and export Financial P&L, Payroll Register, or Defaulters Aging to PDF or Excel (.xlsx).',
          'Backups (Ctrl+B): Take regular encrypted backups to an external folder/USB and use Settings -> Test Restore periodically.',
        ],
      ),
    ];

    return Column(
      children: guides.map((g) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: AppColors.cardBg(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
            initiallyExpanded: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: g.color.withValues(alpha: 0.14),
              child: Icon(g.icon, size: 18, color: g.color),
            ),
            title: Text(
              g.title,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: headingColor),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            children: g.steps.asMap().entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.key + 1}. ',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: g.color),
                    ),
                    Expanded(
                      child: Text(
                        entry.value,
                        style: TextStyle(fontSize: 12.5, color: mutedColor, height: 1.4),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _KeyCapBadge extends StatelessWidget {
  const _KeyCapBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF232A34) : AppColors.inputFill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderCol(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            offset: const Offset(0, 1.5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w800,
          fontSize: 12,
          color: AppColors.headingCol(context),
        ),
      ),
    );
  }
}

class _ScopeBadge extends StatelessWidget {
  const _ScopeBadge({required this.scope});
  final ShortcutScope scope;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (scope) {
      ShortcutScope.global => ('Global App', AppColors.accent),
      ShortcutScope.pos => ('POS Counter', Colors.teal),
      ShortcutScope.purchase => ('Purchase Order', Colors.indigo),
      ShortcutScope.all => ('All', AppColors.textMuted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
