/// Abstract repository for Inventory Management.
library;

import '../../../../core/errors/failures.dart';
import '../../../../core/money/money.dart';
import '../entities/inventory_entities.dart';

abstract interface class InventoryRepository {
  // Brands
  Future<Result<List<Brand>>> getBrands();
  Future<Result<Brand>> createBrand({
    required String name,
    String? description,
    required int createdBy,
  });
  Future<Result<void>> deleteBrand(int id);

  // Categories & Sub-Categories
  Future<Result<List<InventoryCategory>>> getCategories();
  Future<Result<InventoryCategory>> createCategory({
    required String name,
    String? description,
    required int createdBy,
  });
  Future<Result<void>> deleteCategory(int id);

  Future<Result<List<InventorySubCategory>>> getSubCategories({int? categoryId});
  Future<Result<InventorySubCategory>> createSubCategory({
    required int categoryId,
    required String name,
    String? description,
    required int createdBy,
  });
  Future<Result<void>> deleteSubCategory(int id);

  // Items
  Future<Result<List<InventoryItem>>> getItems({int? categoryId, int? brandId, int? subCategoryId, bool? lowStockOnly});
  Future<Result<InventoryItem>> createItem({
    required int categoryId,
    int? subCategoryId,
    int? brandId,
    String? itemCode,
    required String name,
    required String unit,
    required int initialQuantity,
    required Money unitCost,
    Money sellingPrice = const Money(0),
    required int reorderLevel,
    required int createdBy,
  });
  Future<Result<void>> updateItem({
    required int id,
    required int categoryId,
    int? subCategoryId,
    int? brandId,
    String? itemCode,
    required String name,
    required String unit,
    required Money unitCost,
    required Money sellingPrice,
    required int reorderLevel,
  });
  Future<Result<void>> deleteItem(int id);
  Future<Result<List<InventoryItem>>> getLowStockItems();

  // Movements (Stock In / Stock Out)
  Future<Result<InventoryMovement>> recordMovement({
    required int itemId,
    required String movementType, // 'in' or 'out'
    required int quantity,
    required Money unitCost,
    required String reason,
    String? referenceNumber,
    required int createdBy,
    bool allowNegativeStock = false,
  });
  Future<Result<List<InventoryMovement>>> getMovements({int? itemId});

  // Suppliers & Supplier Ledger
  Future<Result<List<Supplier>>> getSuppliers();
  Future<Result<Supplier>> createSupplier({
    required String name,
    String? contactPerson,
    String? phone,
    String? email,
    String? address,
    Money openingBalance = const Money(0),
    required int createdBy,
  });
  Future<Result<List<SupplierLedgerEntry>>> getSupplierLedger(int supplierId);
  Future<Result<void>> recordSupplierPayment({
    required int supplierId,
    required Money amount,
    required String paymentMode,
    String? notes,
    String? referenceNumber,
    required int createdBy,
  });

  // Purchases (Multi-Item Purchase with Supplier Ledger & Cash Book)
  Future<Result<PurchaseRecord>> recordPurchase({
    required String purchaseNumber,
    required int supplierId,
    required List<({int itemId, int quantity, Money unitCost})> items,
    required Money paidAmount,
    required String paymentMode,
    String? invoiceNumber,
    String? notes,
    required int createdBy,
  });
  Future<Result<List<PurchaseRecord>>> getPurchases({int? supplierId});
  Future<Result<List<PurchaseLineItem>>> getPurchaseItems(int purchaseId);

  // Sales / POS Orders (Multi-Item Sale with stock deduction, receipt & Cash Book inflow)
  Future<Result<SaleRecord>> recordSale({
    required String saleNumber,
    required String customerName,
    String? customerPhone,
    String customerType = 'walk_in',
    int? studentId,
    required Money totalAmount,
    Money discountAmount = const Money(0),
    required Money netAmount,
    required Money paidAmount,
    Money changeAmount = const Money(0),
    String paymentMode = 'cash',
    String? notes,
    required List<({int itemId, int quantity, Money unitCost, Money unitPrice})> items,
    required int createdBy,
  });
  Future<Result<List<SaleRecord>>> getSales({String? customerType, DateTime? startDate, DateTime? endDate});
  Future<Result<List<SaleLineItem>>> getSaleItems(int saleId);
  Future<Result<SaleRecord>> recordCustomerUdharPayment({
    required int saleId,
    required Money amount,
    required String paymentMode,
    String? notes,
    required int createdBy,
  });

  // Item Issuance (To Students or Staff with optional Fee Voucher charge)
  Future<Result<ItemIssuance>> issueItem({
    required int itemId,
    required int quantity,
    required Money unitPrice,
    required String recipientType, // 'student' or 'staff'
    int? studentId,
    int? staffId,
    int? feeVoucherId,
    required String reason,
    required int createdBy,
    bool allowNegativeStock = false,
  });
  Future<Result<List<ItemIssuance>>> getItemIssuances({int? itemId, int? studentId, int? staffId});

  // Stock-Take Reconciliation with Maker-Checker
  Future<Result<({StockTakeRecord? record, bool requiresApproval, int? approvalId})>> reconcileStock({
    required int itemId,
    required int actualQuantity,
    String? reason,
    required int reconciledBy,
    Money approvalThreshold = const Money(500000), // 5,000 PKR default
  });

  // Valuation
  Future<Result<StockValuationReport>> getStockValuation();

  // Reset / Empty All Store Inventory Data
  Future<Result<void>> clearAllInventoryData();
}
