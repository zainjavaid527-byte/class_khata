/// Inventory Management Page.
///
/// Organized into 5 dedicated, responsive sheets:
///   1. Stock Sheet: Stock In, Stock Out & Available on-hand balance.
///   2. Purchase Sheet: Purchased items record & wholesale supplier bills.
///   3. Sale Sheet: Sold items record, POS counter & customer bills.
///   4. Suppliers Sheet: Add supplier, vendor khata & payables (kitna dena hai).
///   5. Add Item Sheet: Master products catalog, pricing & alert levels.
library;

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/security/permission_service.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/inventory_providers.dart';
import '../widgets/brand_management_dialog.dart';
import '../widgets/category_management_dialog.dart';
import '../widgets/item_issuance_dialog.dart';
import 'master_items_catalog_view.dart';
import 'pos_sale_screen.dart';
import 'purchase_billing_view.dart';
import 'purchase_order_screen.dart';
import 'sale_billing_view.dart';
import 'stock_management_view.dart';
import 'supplier_management_view.dart';

class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoClearStoreDataIfFirstRun());
  }

  Future<void> _autoClearStoreDataIfFirstRun() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final flagFile = File(p.join(dir.path, 'inventory_wiped_v2.flag'));
      if (!await flagFile.exists()) {
        final dao = ref.read(inventoryDaoProvider);
        await dao.clearAllInventoryData();
        await flagFile.writeAsString('auto_cleared_on_${DateTime.now().toIso8601String()}');
        if (mounted) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(suppliersProvider);
          ref.invalidate(purchasesProvider);
          ref.invalidate(salesProvider);
          ref.invalidate(itemIssuancesProvider);
          ref.invalidate(inventoryMovementsProvider);
          ref.invalidate(stockValuationProvider);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _confirmAndClearAllData(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            SizedBox(width: 8),
            Text('Empty All Store Data?'),
          ],
        ),
        content: const Text(
          'This will permanently clear and delete all store data:\n\n'
          '• Master Items Catalog\n'
          '• Stock In & Stock Out Movements\n'
          '• Purchase Invoices & Consignments\n'
          '• Sales Invoices & POS Counter Records\n'
          '• Suppliers & Khata Ledgers\n\n'
          'This action cannot be undone. You will be able to enter fresh items, purchases, and sales anew.\n\n'
          'Are you sure you want to empty the database now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever, size: 16),
            label: const Text('Empty All Data'),
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if ((confirmed ?? false) && mounted) {
      final currentUser = ref.read(authSessionNotifierProvider);
      final userPermissions = currentUser?.permissions ?? Permission.values.toSet();
      final useCase = ref.read(clearAllInventoryDataUseCaseProvider);
      final res = await useCase(userPermissions: userPermissions);

      if (!mounted) return;

      res.fold(
        onSuccess: (_) {
          ref.invalidate(allInventoryItemsProvider);
          ref.invalidate(inventoryItemsProvider);
          ref.invalidate(suppliersProvider);
          ref.invalidate(purchasesProvider);
          ref.invalidate(salesProvider);
          ref.invalidate(itemIssuancesProvider);
          ref.invalidate(inventoryMovementsProvider);
          ref.invalidate(stockValuationProvider);

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('All inventory, stock, purchases, sales, and suppliers cleared successfully! You can now add fresh data.'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 4),
            ),
          );
        },
        onFailure: (f) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error clearing store data: ${f.message}'),
              backgroundColor: Colors.red,
            ),
          );
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = isDark ? AppColors.darkTextPrimary : AppColors.heading;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Page Header (Ultra-Compact & Responsive)
            LayoutBuilder(
              builder: (context, constraints) {
                return Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Inventory & Store Management',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: headingColor),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.refresh, size: 13),
                          label: const Text('Refresh', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            ref.invalidate(allInventoryItemsProvider);
                            ref.invalidate(inventoryItemsProvider);
                            ref.invalidate(suppliersProvider);
                            ref.invalidate(purchasesProvider);
                            ref.invalidate(salesProvider);
                            ref.invalidate(itemIssuancesProvider);
                            ref.invalidate(inventoryMovementsProvider);
                            ref.invalidate(stockValuationProvider);
                            ref.invalidate(brandsProvider);
                            ref.invalidate(inventoryCategoriesProvider);
                            ref.invalidate(allSubCategoriesProvider);
                          },
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.branding_watermark_outlined, size: 13),
                          label: const Text('Brands', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => showDialog<bool>(
                            context: context,
                            builder: (_) => const BrandManagementDialog(),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.category_outlined, size: 13),
                          label: const Text('Categories', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => showDialog<bool>(
                            context: context,
                            builder: (_) => const CategoryManagementDialog(),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.shopping_cart_outlined, size: 13),
                          label: const Text('New Purchase Bill', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.accent),
                            foregroundColor: isDark ? AppColors.darkTextPrimary : AppColors.accent,
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const PurchaseOrderScreen()),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.outbox_outlined, size: 13),
                          label: const Text('Direct Issue', style: TextStyle(fontSize: 11)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => showDialog<bool>(
                            context: context,
                            builder: (_) => const ItemIssuanceDialog(),
                          ),
                        ),
                        PrimaryButton(
                          label: 'POS Sale Counter (F5)',
                          icon: Icons.point_of_sale,
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const PosSaleScreen()),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.delete_sweep_outlined, size: 13, color: Colors.red),
                          label: const Text('Empty Store Data', style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(color: Colors.red.withValues(alpha: 0.6)),
                          ),
                          onPressed: () => _confirmAndClearAllData(context),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),

            // Tab bar: 5 dedicated sheets (Compact single-line tabs, height 36)
            Container(
              height: 36,
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
              child: TabBar(
                controller: _tabController,
                labelColor: isDark ? AppColors.accentLight : AppColors.accent,
                unselectedLabelColor: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                indicatorColor: isDark ? AppColors.accentLight : AppColors.accent,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.warehouse_outlined, size: 16),
                        SizedBox(width: 6),
                        Text('1. Stock Sheet (In/Out/Baki)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_shipping_outlined, size: 16),
                        SizedBox(width: 6),
                        Text('2. Purchase Sheet (Items & Bills)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.point_of_sale_outlined, size: 16),
                        SizedBox(width: 6),
                        Text('3. Sale Sheet (Items & POS)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_alt_outlined, size: 16),
                        SizedBox(width: 6),
                        Text('4. Supplier Sheet (Vendors & Khata)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 16),
                        SizedBox(width: 6),
                        Text('5. Add Item Sheet (Catalog)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Tab Views: each hosted in its own dedicated sheet file
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: const [
                  StockManagementView(),
                  PurchaseBillingView(),
                  SaleBillingView(),
                  SupplierManagementView(),
                  MasterItemsCatalogView(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
