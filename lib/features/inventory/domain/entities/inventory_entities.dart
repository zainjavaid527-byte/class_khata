/// Domain entities for Inventory Management (Strictly NO barcodes).
library;

import 'package:equatable/equatable.dart';
import '../../../../core/money/money.dart';

// ---------------------------------------------------------------------------
// Brands, Categories & Sub-Categories
// ---------------------------------------------------------------------------

class Brand extends Equatable {
  const Brand({
    required this.id,
    required this.name,
    this.description,
  });

  final int id;
  final String name;
  final String? description;

  @override
  List<Object?> get props => [id, name, description];
}

class InventoryCategory extends Equatable {
  const InventoryCategory({
    required this.id,
    required this.name,
    this.description,
  });

  final int id;
  final String name;
  final String? description;

  @override
  List<Object?> get props => [id, name, description];
}

class InventorySubCategory extends Equatable {
  const InventorySubCategory({
    required this.id,
    required this.categoryId,
    required this.name,
    this.description,
  });

  final int id;
  final int categoryId;
  final String name;
  final String? description;

  @override
  List<Object?> get props => [id, categoryId, name, description];
}

// ---------------------------------------------------------------------------
// Inventory Items
// ---------------------------------------------------------------------------

class InventoryItem extends Equatable {
  const InventoryItem({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    this.subCategoryId,
    this.subCategoryName,
    this.brandId,
    this.brandName,
    this.itemCode,
    required this.name,
    required this.unit,
    required this.quantityOnHand,
    required this.unitCost,
    this.sellingPrice = const Money(0),
    required this.reorderLevel,
  });

  final int id;
  final int categoryId;
  final String categoryName;
  final int? subCategoryId;
  final String? subCategoryName;
  final int? brandId;
  final String? brandName;
  final String? itemCode;
  final String name;
  final String unit; // 'pcs', 'box', 'pack'
  final int quantityOnHand;
  final Money unitCost;
  final Money sellingPrice;
  final int reorderLevel;

  bool get isLowStock => quantityOnHand <= reorderLevel;
  Money get totalValue => unitCost * quantityOnHand;

  @override
  List<Object?> get props => [
        id,
        categoryId,
        categoryName,
        subCategoryId,
        subCategoryName,
        brandId,
        brandName,
        itemCode,
        name,
        unit,
        quantityOnHand,
        unitCost,
        sellingPrice,
        reorderLevel,
      ];
}

class InventoryMovement extends Equatable {
  const InventoryMovement({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.movementType,
    required this.quantity,
    required this.unitCost,
    required this.reason,
    this.referenceNumber,
    required this.movementDate,
  });

  final int id;
  final int itemId;
  final String itemName;
  final String movementType; // 'in', 'out', 'adjustment'
  final int quantity;
  final Money unitCost;
  final String reason;
  final String? referenceNumber;
  final DateTime movementDate;

  bool get isIn => movementType.toLowerCase() == 'in';
  bool get isOut => movementType.toLowerCase() == 'out';

  @override
  List<Object?> get props => [
        id,
        itemId,
        itemName,
        movementType,
        quantity,
        unitCost,
        reason,
        referenceNumber,
        movementDate,
      ];
}

class StockTakeRecord extends Equatable {
  const StockTakeRecord({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.recordedQuantity,
    required this.actualQuantity,
    required this.discrepancy,
    this.reason,
    required this.reconciledAt,
  });

  final int id;
  final int itemId;
  final String itemName;
  final int recordedQuantity;
  final int actualQuantity;
  final int discrepancy;
  final String? reason;
  final DateTime reconciledAt;

  bool get hasDiscrepancy => discrepancy != 0;

  @override
  List<Object?> get props => [
        id,
        itemId,
        itemName,
        recordedQuantity,
        actualQuantity,
        discrepancy,
        reason,
        reconciledAt,
      ];
}

// ---------------------------------------------------------------------------
// Suppliers & Supplier Ledger
// ---------------------------------------------------------------------------

class Supplier extends Equatable {
  const Supplier({
    required this.id,
    required this.name,
    this.contactPerson,
    this.phone,
    this.email,
    this.address,
    required this.openingBalance,
    required this.currentBalance,
  });

  final int id;
  final String name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final Money openingBalance;
  final Money currentBalance;

  @override
  List<Object?> get props => [
        id,
        name,
        contactPerson,
        phone,
        email,
        address,
        openingBalance,
        currentBalance,
      ];
}

class SupplierLedgerEntry extends Equatable {
  const SupplierLedgerEntry({
    required this.id,
    required this.supplierId,
    required this.transactionType,
    required this.amount,
    this.referenceNumber,
    this.notes,
    required this.transactionDate,
  });

  final int id;
  final int supplierId;
  final String transactionType; // 'purchase', 'payment', 'return', 'opening_balance'
  final Money amount;
  final String? referenceNumber;
  final String? notes;
  final DateTime transactionDate;

  bool get isPurchase => transactionType == 'purchase';
  bool get isPayment => transactionType == 'payment';

  @override
  List<Object?> get props => [
        id,
        supplierId,
        transactionType,
        amount,
        referenceNumber,
        notes,
        transactionDate,
      ];
}

// ---------------------------------------------------------------------------
// Purchases & Line Items
// ---------------------------------------------------------------------------

class PurchaseLineItem extends Equatable {
  const PurchaseLineItem({
    required this.id,
    required this.purchaseId,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unitCost,
    required this.totalCost,
  });

  final int id;
  final int purchaseId;
  final int itemId;
  final String itemName;
  final int quantity;
  final Money unitCost;
  final Money totalCost;

  @override
  List<Object?> get props => [
        id,
        purchaseId,
        itemId,
        itemName,
        quantity,
        unitCost,
        totalCost,
      ];
}

class PurchaseRecord extends Equatable {
  const PurchaseRecord({
    required this.id,
    required this.purchaseNumber,
    required this.supplierId,
    required this.supplierName,
    required this.totalAmount,
    required this.paidAmount,
    required this.paymentMode,
    this.invoiceNumber,
    this.notes,
    required this.purchaseDate,
    this.items = const [],
  });

  final int id;
  final String purchaseNumber;
  final int supplierId;
  final String supplierName;
  final Money totalAmount;
  final Money paidAmount;
  final String paymentMode;
  final String? invoiceNumber;
  final String? notes;
  final DateTime purchaseDate;
  final List<PurchaseLineItem> items;

  Money get balanceDue => totalAmount - paidAmount;
  bool get isFullPaid => balanceDue.paisa == 0;
  bool get isFullUdhar => paidAmount.paisa == 0;
  bool get isPartialUdhar => paidAmount.paisa > 0 && balanceDue.paisa > 0;

  @override
  List<Object?> get props => [
        id,
        purchaseNumber,
        supplierId,
        supplierName,
        totalAmount,
        paidAmount,
        paymentMode,
        invoiceNumber,
        notes,
        purchaseDate,
        items,
      ];
}

// ---------------------------------------------------------------------------
// Sales / POS Orders & Line Items
// ---------------------------------------------------------------------------

class SaleLineItem extends Equatable {
  const SaleLineItem({
    required this.id,
    required this.saleId,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unitCost,
    required this.unitPrice,
    required this.totalAmount,
  });

  final int id;
  final int saleId;
  final int itemId;
  final String itemName;
  final int quantity;
  final Money unitCost;
  final Money unitPrice;
  final Money totalAmount;

  @override
  List<Object?> get props => [
        id,
        saleId,
        itemId,
        itemName,
        quantity,
        unitCost,
        unitPrice,
        totalAmount,
      ];
}

class SaleRecord extends Equatable {
  const SaleRecord({
    required this.id,
    required this.saleNumber,
    required this.customerName,
    this.customerPhone,
    required this.customerType,
    this.studentId,
    this.studentName,
    required this.totalAmount,
    required this.discountAmount,
    required this.netAmount,
    required this.paidAmount,
    required this.changeAmount,
    required this.paymentMode,
    this.notes,
    required this.saleDate,
    this.items = const [],
  });

  final int id;
  final String saleNumber;
  final String customerName;
  final String? customerPhone;
  final String customerType; // 'walk_in', 'student', 'staff'
  final int? studentId;
  final String? studentName;
  final Money totalAmount;
  final Money discountAmount;
  final Money netAmount;
  final Money paidAmount;
  final Money changeAmount;
  final String paymentMode;
  final String? notes;
  final DateTime saleDate;
  final List<SaleLineItem> items;

  Money get dueAmount {
    final diff = netAmount.paisa - paidAmount.paisa;
    return diff > 0 ? Money.fromPaisa(diff) : const Money(0);
  }

  bool get isFullPaid => dueAmount.paisa == 0;
  bool get isFullUdhar => paidAmount.paisa == 0;
  bool get isPartialUdhar => !isFullPaid && !isFullUdhar;

  @override
  List<Object?> get props => [
        id,
        saleNumber,
        customerName,
        customerPhone,
        customerType,
        studentId,
        studentName,
        totalAmount,
        discountAmount,
        netAmount,
        paidAmount,
        changeAmount,
        paymentMode,
        notes,
        saleDate,
        items,
      ];
}

// ---------------------------------------------------------------------------
// Item Issuances
// ---------------------------------------------------------------------------

class ItemIssuance extends Equatable {
  const ItemIssuance({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unitPrice,
    required this.recipientType,
    this.studentId,
    this.studentName,
    this.staffId,
    this.staffName,
    this.feeVoucherId,
    required this.reason,
    required this.issuedDate,
  });

  final int id;
  final int itemId;
  final String itemName;
  final int quantity;
  final Money unitPrice;
  final String recipientType; // 'student' or 'staff'
  final int? studentId;
  final String? studentName;
  final int? staffId;
  final String? staffName;
  final int? feeVoucherId;
  final String reason;
  final DateTime issuedDate;

  Money get totalCharge => unitPrice * quantity;

  @override
  List<Object?> get props => [
        id,
        itemId,
        itemName,
        quantity,
        unitPrice,
        recipientType,
        studentId,
        studentName,
        staffId,
        staffName,
        feeVoucherId,
        reason,
        issuedDate,
      ];
}

// ---------------------------------------------------------------------------
// Valuation
// ---------------------------------------------------------------------------

class StockValuationItem extends Equatable {
  const StockValuationItem({
    required this.itemId,
    required this.itemName,
    required this.categoryName,
    this.brandName,
    this.subCategoryName,
    required this.unit,
    required this.quantityOnHand,
    required this.unitCost,
    required this.totalValuation,
    required this.reorderLevel,
    required this.isLowStock,
  });

  final int itemId;
  final String itemName;
  final String categoryName;
  final String? brandName;
  final String? subCategoryName;
  final String unit;
  final int quantityOnHand;
  final Money unitCost;
  final Money totalValuation;
  final int reorderLevel;
  final bool isLowStock;

  @override
  List<Object?> get props => [
        itemId,
        itemName,
        categoryName,
        brandName,
        subCategoryName,
        unit,
        quantityOnHand,
        unitCost,
        totalValuation,
        reorderLevel,
        isLowStock,
      ];
}

class StockValuationReport extends Equatable {
  const StockValuationReport({
    required this.items,
    required this.totalInventoryValue,
    required this.totalItemsCount,
    required this.lowStockCount,
  });

  final List<StockValuationItem> items;
  final Money totalInventoryValue;
  final int totalItemsCount;
  final int lowStockCount;

  @override
  List<Object?> get props => [
        items,
        totalInventoryValue,
        totalItemsCount,
        lowStockCount,
      ];
}
