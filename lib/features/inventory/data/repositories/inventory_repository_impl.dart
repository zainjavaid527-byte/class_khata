/// Inventory repository implementation.
library;

import 'package:drift/drift.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/money/money.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../datasources/inventory_dao.dart';

class InventoryRepositoryImpl implements InventoryRepository {
  const InventoryRepositoryImpl(this._dao);
  final InventoryDao _dao;

  // ---------------------------------------------------------------------------
  // Brands
  // ---------------------------------------------------------------------------

  @override
  Future<Result<List<Brand>>> getBrands() async {
    try {
      final rows = await _dao.getBrands();
      final list = rows.map((r) => Brand(id: r.id, name: r.name, description: r.description)).toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getBrands error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch brands.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<Brand>> createBrand({
    required String name,
    String? description,
    required int createdBy,
  }) async {
    try {
      final id = await _dao.insertBrand(
        BrandsTableCompanion.insert(
          name: name,
          description: Value(description),
          createdBy: Value(createdBy),
        ),
      );
      return Success(Brand(id: id, name: name, description: description));
    } catch (e, st) {
      await AppLogger.instance.error('createBrand error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not create brand.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteBrand(int id) async {
    try {
      await _dao.deleteBrand(id);
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('deleteBrand error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not delete brand.', technicalDetail: e.toString()));
    }
  }

  // ---------------------------------------------------------------------------
  // Categories & Sub-Categories
  // ---------------------------------------------------------------------------

  @override
  Future<Result<List<InventoryCategory>>> getCategories() async {
    try {
      final rows = await _dao.getCategories();
      final list = rows
          .map((r) => InventoryCategory(
                id: r.id,
                name: r.name,
                description: r.description,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getCategories error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch inventory categories.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<InventoryCategory>> createCategory({
    required String name,
    String? description,
    required int createdBy,
  }) async {
    try {
      final id = await _dao.insertCategory(
        InventoryCategoriesTableCompanion.insert(
          name: name,
          description: Value(description),
          createdBy: Value(createdBy),
        ),
      );
      return Success(InventoryCategory(id: id, name: name, description: description));
    } catch (e, st) {
      await AppLogger.instance.error('createCategory error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not create category.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteCategory(int id) async {
    try {
      await _dao.deleteCategory(id);
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('deleteCategory error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not delete category.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<List<InventorySubCategory>>> getSubCategories({int? categoryId}) async {
    try {
      final rows = await _dao.getSubCategories(categoryId: categoryId);
      final list = rows
          .map((r) => InventorySubCategory(
                id: r.id,
                categoryId: r.categoryId,
                name: r.name,
                description: r.description,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getSubCategories error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch sub-categories.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<InventorySubCategory>> createSubCategory({
    required int categoryId,
    required String name,
    String? description,
    required int createdBy,
  }) async {
    try {
      final id = await _dao.insertSubCategory(
        InventorySubCategoriesTableCompanion.insert(
          categoryId: categoryId,
          name: name,
          description: Value(description),
          createdBy: Value(createdBy),
        ),
      );
      return Success(InventorySubCategory(
        id: id,
        categoryId: categoryId,
        name: name,
        description: description,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('createSubCategory error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not create sub-category.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteSubCategory(int id) async {
    try {
      await _dao.deleteSubCategory(id);
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('deleteSubCategory error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not delete sub-category.', technicalDetail: e.toString()));
    }
  }

  // ---------------------------------------------------------------------------
  // Items Catalog
  // ---------------------------------------------------------------------------

  @override
  Future<Result<List<InventoryItem>>> getItems({
    int? categoryId,
    int? brandId,
    int? subCategoryId,
    bool? lowStockOnly,
  }) async {
    try {
      var rows = await _dao.getItems(categoryId: categoryId, lowStockOnly: lowStockOnly);
      if (brandId != null) {
        rows = rows.where((r) => r.brandId == brandId).toList();
      }
      if (subCategoryId != null) {
        rows = rows.where((r) => r.subCategoryId == subCategoryId).toList();
      }

      final categories = await _dao.getCategories();
      final catMap = {for (final c in categories) c.id: c.name};

      final brands = await _dao.getBrands();
      final brandMap = {for (final b in brands) b.id: b.name};

      final subCats = await _dao.getSubCategories();
      final subCatMap = {for (final s in subCats) s.id: s.name};

      final list = rows
          .map((r) => InventoryItem(
                id: r.id,
                categoryId: r.categoryId,
                categoryName: catMap[r.categoryId] ?? 'General',
                subCategoryId: r.subCategoryId,
                subCategoryName: r.subCategoryId != null ? subCatMap[r.subCategoryId] : null,
                brandId: r.brandId,
                brandName: r.brandId != null ? brandMap[r.brandId] : null,
                itemCode: r.itemCode,
                name: r.name,
                unit: r.unit,
                quantityOnHand: r.quantityOnHand,
                unitCost: Money.fromPaisa(r.unitCostPaisa),
                sellingPrice: Money.fromPaisa(r.sellingPricePaisa),
                reorderLevel: r.reorderLevel,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getItems error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch inventory items.', technicalDetail: e.toString()));
    }
  }

  @override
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
  }) async {
    try {
      final id = await _dao.insertItem(
        InventoryItemsTableCompanion.insert(
          categoryId: categoryId,
          subCategoryId: Value(subCategoryId),
          brandId: Value(brandId),
          itemCode: Value(itemCode),
          name: name,
          unit: Value(unit),
          quantityOnHand: Value(initialQuantity),
          unitCostPaisa: Value(unitCost.paisa),
          sellingPricePaisa: Value(sellingPrice.paisa),
          reorderLevel: Value(reorderLevel),
          createdBy: Value(createdBy),
        ),
      );

      if (initialQuantity > 0) {
        await _dao.recordMovementTransaction(
          itemId: id,
          movementType: 'in',
          quantity: initialQuantity,
          unitCostPaisa: unitCost.paisa,
          reason: 'Initial opening stock',
          createdBy: createdBy,
        );
      }

      final categories = await _dao.getCategories();
      final cat = categories.where((c) => c.id == categoryId).firstOrNull;
      final brands = await _dao.getBrands();
      final brand = brands.where((b) => b.id == brandId).firstOrNull;
      final subCats = await _dao.getSubCategories();
      final subCat = subCats.where((s) => s.id == subCategoryId).firstOrNull;

      return Success(InventoryItem(
        id: id,
        categoryId: categoryId,
        categoryName: cat?.name ?? 'General',
        subCategoryId: subCategoryId,
        subCategoryName: subCat?.name,
        brandId: brandId,
        brandName: brand?.name,
        itemCode: itemCode,
        name: name,
        unit: unit,
        quantityOnHand: initialQuantity,
        unitCost: unitCost,
        sellingPrice: sellingPrice,
        reorderLevel: reorderLevel,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('createItem error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not create inventory item.', technicalDetail: e.toString()));
    }
  }

  @override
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
  }) async {
    try {
      await _dao.updateItem(
        id,
        InventoryItemsTableCompanion(
          categoryId: Value(categoryId),
          subCategoryId: Value(subCategoryId),
          brandId: Value(brandId),
          itemCode: Value(itemCode),
          name: Value(name),
          unit: Value(unit),
          unitCostPaisa: Value(unitCost.paisa),
          sellingPricePaisa: Value(sellingPrice.paisa),
          reorderLevel: Value(reorderLevel),
        ),
      );
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('updateItem error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not update inventory item.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<void>> deleteItem(int id) async {
    try {
      await _dao.deleteItem(id);
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('deleteItem error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not delete inventory item.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<List<InventoryItem>>> getLowStockItems() async {
    return getItems(lowStockOnly: true);
  }

  // ---------------------------------------------------------------------------
  // Stock Movements
  // ---------------------------------------------------------------------------

  @override
  Future<Result<InventoryMovement>> recordMovement({
    required int itemId,
    required String movementType,
    required int quantity,
    required Money unitCost,
    required String reason,
    String? referenceNumber,
    required int createdBy,
    bool allowNegativeStock = false,
  }) async {
    try {
      final res = await _dao.recordMovementTransaction(
        itemId: itemId,
        movementType: movementType,
        quantity: quantity,
        unitCostPaisa: unitCost.paisa,
        reason: reason,
        referenceNumber: referenceNumber,
        createdBy: createdBy,
        allowNegativeStock: allowNegativeStock,
      );

      return Success(InventoryMovement(
        id: res.movement.id,
        itemId: res.movement.itemId,
        itemName: res.itemName,
        movementType: res.movement.movementType,
        quantity: res.movement.quantity,
        unitCost: Money.fromPaisa(res.movement.unitCostPaisa),
        reason: res.movement.reason,
        referenceNumber: res.movement.referenceNumber,
        movementDate: res.movement.movementDate,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('recordMovement error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not record stock movement: ${e.toString()}'));
    }
  }

  @override
  Future<Result<List<InventoryMovement>>> getMovements({int? itemId}) async {
    try {
      final rows = await _dao.getMovements(itemId: itemId);
      final items = await _dao.getItems();
      final itemMap = {for (final it in items) it.id: it.name};

      final list = rows
          .map((r) => InventoryMovement(
                id: r.id,
                itemId: r.itemId,
                itemName: itemMap[r.itemId] ?? 'Item #${r.itemId}',
                movementType: r.movementType,
                quantity: r.quantity,
                unitCost: Money.fromPaisa(r.unitCostPaisa),
                reason: r.reason,
                referenceNumber: r.referenceNumber,
                movementDate: r.movementDate,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getMovements error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch stock movements.', technicalDetail: e.toString()));
    }
  }

  // ---------------------------------------------------------------------------
  // Suppliers & Supplier Ledger
  // ---------------------------------------------------------------------------

  @override
  Future<Result<List<Supplier>>> getSuppliers() async {
    try {
      final rows = await _dao.getSuppliers();
      final list = rows
          .map((r) => Supplier(
                id: r.id,
                name: r.name,
                contactPerson: r.contactPerson,
                phone: r.phone,
                email: r.email,
                address: r.address,
                openingBalance: Money.fromPaisa(r.openingBalancePaisa),
                currentBalance: Money.fromPaisa(r.currentBalancePaisa),
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getSuppliers error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch suppliers.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<Supplier>> createSupplier({
    required String name,
    String? contactPerson,
    String? phone,
    String? email,
    String? address,
    Money openingBalance = const Money(0),
    required int createdBy,
  }) async {
    try {
      final id = await _dao.insertSupplier(
        SuppliersTableCompanion.insert(
          name: name,
          contactPerson: Value(contactPerson),
          phone: Value(phone),
          email: Value(email),
          address: Value(address),
          openingBalancePaisa: Value(openingBalance.paisa),
          currentBalancePaisa: Value(openingBalance.paisa),
          createdBy: Value(createdBy),
        ),
      );

      if (openingBalance.paisa > 0) {
        await _dao.db.into(_dao.db.supplierLedgerTable).insert(
              SupplierLedgerTableCompanion.insert(
                supplierId: id,
                transactionType: 'opening_balance',
                amountPaisa: openingBalance.paisa,
                referenceNumber: const Value('OPENING-BAL'),
                notes: const Value('Opening credit balance'),
                createdBy: Value(createdBy),
              ),
            );
      }

      return Success(Supplier(
        id: id,
        name: name,
        contactPerson: contactPerson,
        phone: phone,
        email: email,
        address: address,
        openingBalance: openingBalance,
        currentBalance: openingBalance,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('createSupplier error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not create supplier.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<List<SupplierLedgerEntry>>> getSupplierLedger(int supplierId) async {
    try {
      final rows = await _dao.getSupplierLedger(supplierId);
      final list = rows
          .map((r) => SupplierLedgerEntry(
                id: r.id,
                supplierId: r.supplierId,
                transactionType: r.transactionType,
                amount: Money.fromPaisa(r.amountPaisa),
                referenceNumber: r.referenceNumber,
                notes: r.notes,
                transactionDate: r.transactionDate,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getSupplierLedger error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch supplier ledger.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<void>> recordSupplierPayment({
    required int supplierId,
    required Money amount,
    required String paymentMode,
    String? notes,
    String? referenceNumber,
    required int createdBy,
  }) async {
    try {
      await _dao.recordSupplierPaymentTransaction(
        supplierId: supplierId,
        amountPaisa: amount.paisa,
        paymentMode: paymentMode,
        notes: notes,
        referenceNumber: referenceNumber,
        createdBy: createdBy,
      );
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('recordSupplierPayment error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not record payment to supplier: ${e.toString()}'));
    }
  }

  // ---------------------------------------------------------------------------
  // Purchases
  // ---------------------------------------------------------------------------

  @override
  Future<Result<PurchaseRecord>> recordPurchase({
    required String purchaseNumber,
    required int supplierId,
    required List<({int itemId, int quantity, Money unitCost})> items,
    required Money paidAmount,
    required String paymentMode,
    String? invoiceNumber,
    String? notes,
    required int createdBy,
  }) async {
    try {
      final mappedItems = items
          .map((it) => (
                itemId: it.itemId,
                quantity: it.quantity,
                unitCostPaisa: it.unitCost.paisa,
              ))
          .toList();

      final purchaseRow = await _dao.recordPurchaseTransaction(
        purchaseNumber: purchaseNumber,
        supplierId: supplierId,
        items: mappedItems,
        paidAmountPaisa: paidAmount.paisa,
        paymentMode: paymentMode,
        invoiceNumber: invoiceNumber,
        notes: notes,
        createdBy: createdBy,
      );

      final supplier = await _dao.getSupplierById(supplierId);
      final rawItems = await _dao.getPurchaseItems(purchaseRow.id);
      final allItems = await _dao.getItems();
      final itemMap = {for (final it in allItems) it.id: it.name};

      final lineItems = rawItems
          .map((it) => PurchaseLineItem(
                id: it.id,
                purchaseId: it.purchaseId,
                itemId: it.itemId,
                itemName: itemMap[it.itemId] ?? 'Item #${it.itemId}',
                quantity: it.quantity,
                unitCost: Money.fromPaisa(it.unitCostPaisa),
                totalCost: Money.fromPaisa(it.totalCostPaisa),
              ))
          .toList();

      return Success(PurchaseRecord(
        id: purchaseRow.id,
        purchaseNumber: purchaseRow.purchaseNumber,
        supplierId: purchaseRow.supplierId,
        supplierName: supplier.name,
        totalAmount: Money.fromPaisa(purchaseRow.totalAmountPaisa),
        paidAmount: Money.fromPaisa(purchaseRow.paidAmountPaisa),
        paymentMode: purchaseRow.paymentMode,
        invoiceNumber: purchaseRow.invoiceNumber,
        notes: purchaseRow.notes,
        purchaseDate: purchaseRow.purchaseDate,
        items: lineItems,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('recordPurchase error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not record purchase: ${e.toString()}'));
    }
  }

  @override
  Future<Result<List<PurchaseRecord>>> getPurchases({int? supplierId}) async {
    try {
      final rows = await _dao.getPurchases(supplierId: supplierId);
      final suppliers = await _dao.getSuppliers();
      final supplierMap = {for (final s in suppliers) s.id: s.name};

      final list = <PurchaseRecord>[];
      for (final r in rows) {
        list.add(PurchaseRecord(
          id: r.id,
          purchaseNumber: r.purchaseNumber,
          supplierId: r.supplierId,
          supplierName: supplierMap[r.supplierId] ?? 'Supplier #${r.supplierId}',
          totalAmount: Money.fromPaisa(r.totalAmountPaisa),
          paidAmount: Money.fromPaisa(r.paidAmountPaisa),
          paymentMode: r.paymentMode,
          invoiceNumber: r.invoiceNumber,
          notes: r.notes,
          purchaseDate: r.purchaseDate,
        ));
      }
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getPurchases error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch purchases.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<List<PurchaseLineItem>>> getPurchaseItems(int purchaseId) async {
    try {
      final rawItems = await _dao.getPurchaseItems(purchaseId);
      final allItems = await _dao.getItems();
      final itemMap = {for (final it in allItems) it.id: it.name};

      final list = rawItems
          .map((it) => PurchaseLineItem(
                id: it.id,
                purchaseId: it.purchaseId,
                itemId: it.itemId,
                itemName: itemMap[it.itemId] ?? 'Item #${it.itemId}',
                quantity: it.quantity,
                unitCost: Money.fromPaisa(it.unitCostPaisa),
                totalCost: Money.fromPaisa(it.totalCostPaisa),
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getPurchaseItems error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch purchase items.', technicalDetail: e.toString()));
    }
  }

  // ---------------------------------------------------------------------------
  // Sales / POS Orders
  // ---------------------------------------------------------------------------

  @override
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
  }) async {
    try {
      final mappedItems = items
          .map((it) => (
                itemId: it.itemId,
                quantity: it.quantity,
                unitCostPaisa: it.unitCost.paisa,
                unitPricePaisa: it.unitPrice.paisa,
              ))
          .toList();

      final saleRow = await _dao.recordSaleTransaction(
        saleNumber: saleNumber,
        customerName: customerName,
        customerPhone: customerPhone,
        customerType: customerType,
        studentId: studentId,
        totalAmountPaisa: totalAmount.paisa,
        discountPaisa: discountAmount.paisa,
        netAmountPaisa: netAmount.paisa,
        paidAmountPaisa: paidAmount.paisa,
        changeAmountPaisa: changeAmount.paisa,
        paymentMode: paymentMode,
        notes: notes,
        items: mappedItems,
        createdBy: createdBy,
      );

      final rawItems = await _dao.getSaleItems(saleRow.id);
      final allItems = await _dao.getItems();
      final itemMap = {for (final it in allItems) it.id: it.name};

      final lineItems = rawItems
          .map((it) => SaleLineItem(
                id: it.id,
                saleId: it.saleId,
                itemId: it.itemId,
                itemName: itemMap[it.itemId] ?? 'Item #${it.itemId}',
                quantity: it.quantity,
                unitCost: Money.fromPaisa(it.unitCostPaisa),
                unitPrice: Money.fromPaisa(it.unitPricePaisa),
                totalAmount: Money.fromPaisa(it.totalPaisa),
              ))
          .toList();

      return Success(SaleRecord(
        id: saleRow.id,
        saleNumber: saleRow.saleNumber,
        customerName: saleRow.customerName,
        customerPhone: saleRow.customerPhone,
        customerType: saleRow.customerType,
        studentId: saleRow.studentId,
        totalAmount: Money.fromPaisa(saleRow.totalAmountPaisa),
        discountAmount: Money.fromPaisa(saleRow.discountPaisa),
        netAmount: Money.fromPaisa(saleRow.netAmountPaisa),
        paidAmount: Money.fromPaisa(saleRow.paidAmountPaisa),
        changeAmount: Money.fromPaisa(saleRow.changeAmountPaisa),
        paymentMode: saleRow.paymentMode,
        notes: saleRow.notes,
        saleDate: saleRow.saleDate,
        items: lineItems,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('recordSale error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not record sale: ${e.toString()}'));
    }
  }

  @override
  Future<Result<List<SaleRecord>>> getSales({String? customerType, DateTime? startDate, DateTime? endDate}) async {
    try {
      final rows = await _dao.getSales(customerType: customerType, startDate: startDate, endDate: endDate);
      final list = rows
          .map((r) => SaleRecord(
                id: r.id,
                saleNumber: r.saleNumber,
                customerName: r.customerName,
                customerPhone: r.customerPhone,
                customerType: r.customerType,
                studentId: r.studentId,
                totalAmount: Money.fromPaisa(r.totalAmountPaisa),
                discountAmount: Money.fromPaisa(r.discountPaisa),
                netAmount: Money.fromPaisa(r.netAmountPaisa),
                paidAmount: Money.fromPaisa(r.paidAmountPaisa),
                changeAmount: Money.fromPaisa(r.changeAmountPaisa),
                paymentMode: r.paymentMode,
                notes: r.notes,
                saleDate: r.saleDate,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getSales error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch sales.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<List<SaleLineItem>>> getSaleItems(int saleId) async {
    try {
      final rows = await _dao.getSaleItems(saleId);
      final allItems = await _dao.getItems();
      final itemMap = {for (final it in allItems) it.id: it.name};

      final list = rows
          .map((r) => SaleLineItem(
                id: r.id,
                saleId: r.saleId,
                itemId: r.itemId,
                itemName: itemMap[r.itemId] ?? 'Item #${r.itemId}',
                quantity: r.quantity,
                unitCost: Money.fromPaisa(r.unitCostPaisa),
                unitPrice: Money.fromPaisa(r.unitPricePaisa),
                totalAmount: Money.fromPaisa(r.totalPaisa),
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getSaleItems error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch sale line items.', technicalDetail: e.toString()));
    }
  }

  @override
  Future<Result<SaleRecord>> recordCustomerUdharPayment({
    required int saleId,
    required Money amount,
    required String paymentMode,
    String? notes,
    required int createdBy,
  }) async {
    try {
      final saleRow = await _dao.recordCustomerUdharPayment(
        saleId: saleId,
        amountPaisa: amount.paisa,
        paymentMode: paymentMode,
        notes: notes,
        createdBy: createdBy,
      );

      final rawItems = await _dao.getSaleItems(saleRow.id);
      final allItems = await _dao.getItems();
      final itemMap = {for (final it in allItems) it.id: it.name};

      final lineItems = rawItems
          .map((it) => SaleLineItem(
                id: it.id,
                saleId: it.saleId,
                itemId: it.itemId,
                itemName: itemMap[it.itemId] ?? 'Item #${it.itemId}',
                quantity: it.quantity,
                unitCost: Money.fromPaisa(it.unitCostPaisa),
                unitPrice: Money.fromPaisa(it.unitPricePaisa),
                totalAmount: Money.fromPaisa(it.totalPaisa),
              ))
          .toList();

      return Success(SaleRecord(
        id: saleRow.id,
        saleNumber: saleRow.saleNumber,
        customerName: saleRow.customerName,
        customerPhone: saleRow.customerPhone,
        customerType: saleRow.customerType,
        studentId: saleRow.studentId,
        totalAmount: Money.fromPaisa(saleRow.totalAmountPaisa),
        discountAmount: Money.fromPaisa(saleRow.discountPaisa),
        netAmount: Money.fromPaisa(saleRow.netAmountPaisa),
        paidAmount: Money.fromPaisa(saleRow.paidAmountPaisa),
        changeAmount: Money.fromPaisa(saleRow.changeAmountPaisa),
        paymentMode: saleRow.paymentMode,
        notes: saleRow.notes,
        saleDate: saleRow.saleDate,
        items: lineItems,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('recordCustomerUdharPayment error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not record udhaar payment: ${e.toString()}'));
    }
  }

  // ---------------------------------------------------------------------------
  // Item Issuances
  // ---------------------------------------------------------------------------

  @override
  Future<Result<ItemIssuance>> issueItem({
    required int itemId,
    required int quantity,
    required Money unitPrice,
    required String recipientType,
    int? studentId,
    int? staffId,
    int? feeVoucherId,
    required String reason,
    required int createdBy,
    bool allowNegativeStock = false,
  }) async {
    try {
      final row = await _dao.issueItemTransaction(
        itemId: itemId,
        quantity: quantity,
        unitPricePaisa: unitPrice.paisa,
        recipientType: recipientType,
        studentId: studentId,
        staffId: staffId,
        feeVoucherId: feeVoucherId,
        reason: reason,
        createdBy: createdBy,
        allowNegativeStock: allowNegativeStock,
      );

      final item = await _dao.getItemById(itemId);
      String? studentName;
      String? staffName;

      if (studentId != null) {
        final st = await (_dao.db.select(_dao.db.studentsTable)..where((t) => t.id.equals(studentId))).getSingleOrNull();
        studentName = st?.name;
      }
      if (staffId != null) {
        final sp = await (_dao.db.select(_dao.db.staffMembersTable)..where((t) => t.id.equals(staffId))).getSingleOrNull();
        staffName = sp?.name;
      }

      return Success(ItemIssuance(
        id: row.id,
        itemId: row.itemId,
        itemName: item.name,
        quantity: row.quantity,
        unitPrice: Money.fromPaisa(row.unitPricePaisa),
        recipientType: row.recipientType,
        studentId: row.studentId,
        studentName: studentName,
        staffId: row.staffId,
        staffName: staffName,
        feeVoucherId: row.feeVoucherId,
        reason: row.reason,
        issuedDate: row.issuedDate,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('issueItem error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not issue item: ${e.toString()}'));
    }
  }

  @override
  Future<Result<List<ItemIssuance>>> getItemIssuances({int? itemId, int? studentId, int? staffId}) async {
    try {
      final rows = await _dao.getItemIssuances(itemId: itemId, studentId: studentId, staffId: staffId);
      final items = await _dao.getItems();
      final itemMap = {for (final it in items) it.id: it.name};

      final list = rows
          .map((r) => ItemIssuance(
                id: r.id,
                itemId: r.itemId,
                itemName: itemMap[r.itemId] ?? 'Item #${r.itemId}',
                quantity: r.quantity,
                unitPrice: Money.fromPaisa(r.unitPricePaisa),
                recipientType: r.recipientType,
                studentId: r.studentId,
                staffId: r.staffId,
                feeVoucherId: r.feeVoucherId,
                reason: r.reason,
                issuedDate: r.issuedDate,
              ))
          .toList();
      return Success(list);
    } catch (e, st) {
      await AppLogger.instance.error('getItemIssuances error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not fetch issuances.', technicalDetail: e.toString()));
    }
  }

  // ---------------------------------------------------------------------------
  // Stock-Take Reconciliation
  // ---------------------------------------------------------------------------

  @override
  Future<Result<({StockTakeRecord? record, bool requiresApproval, int? approvalId})>> reconcileStock({
    required int itemId,
    required int actualQuantity,
    String? reason,
    required int reconciledBy,
    Money approvalThreshold = const Money(500000),
  }) async {
    try {
      final res = await _dao.reconcileStockTransaction(
        itemId: itemId,
        actualQuantity: actualQuantity,
        reason: reason,
        reconciledBy: reconciledBy,
        approvalThresholdPaisa: approvalThreshold.paisa,
      );

      StockTakeRecord? record;
      if (res.stockTake != null) {
        record = StockTakeRecord(
          id: res.stockTake!.id,
          itemId: res.stockTake!.itemId,
          itemName: res.itemName,
          recordedQuantity: res.stockTake!.recordedQuantity,
          actualQuantity: res.stockTake!.actualQuantity,
          discrepancy: res.stockTake!.discrepancy,
          reason: res.stockTake!.reason,
          reconciledAt: res.stockTake!.reconciledAt,
        );
      }

      return Success((
        record: record,
        requiresApproval: res.requiresApproval,
        approvalId: res.approvalId,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('reconcileStock error', error: e, stack: st);
      return Failure(DatabaseFailure('Stock reconciliation failed: ${e.toString()}'));
    }
  }

  // ---------------------------------------------------------------------------
  // Valuation Report
  // ---------------------------------------------------------------------------

  @override
  Future<Result<StockValuationReport>> getStockValuation() async {
    try {
      final items = await _dao.getItems();
      final categories = await _dao.getCategories();
      final catMap = {for (final c in categories) c.id: c.name};

      final brands = await _dao.getBrands();
      final brandMap = {for (final b in brands) b.id: b.name};

      final subCats = await _dao.getSubCategories();
      final subCatMap = {for (final s in subCats) s.id: s.name};

      int totalValuationPaisa = 0;
      int lowStockCount = 0;
      final valItems = <StockValuationItem>[];

      for (final item in items) {
        final lineVal = item.quantityOnHand * item.unitCostPaisa;
        totalValuationPaisa += lineVal;
        final isLow = item.quantityOnHand <= item.reorderLevel;
        if (isLow) lowStockCount++;

        valItems.add(StockValuationItem(
          itemId: item.id,
          itemName: item.name,
          categoryName: catMap[item.categoryId] ?? 'General',
          brandName: item.brandId != null ? brandMap[item.brandId] : null,
          subCategoryName: item.subCategoryId != null ? subCatMap[item.subCategoryId] : null,
          unit: item.unit,
          quantityOnHand: item.quantityOnHand,
          unitCost: Money.fromPaisa(item.unitCostPaisa),
          totalValuation: Money.fromPaisa(lineVal),
          reorderLevel: item.reorderLevel,
          isLowStock: isLow,
        ));
      }

      return Success(StockValuationReport(
        items: valItems,
        totalInventoryValue: Money.fromPaisa(totalValuationPaisa),
        totalItemsCount: items.length,
        lowStockCount: lowStockCount,
      ));
    } catch (e, st) {
      await AppLogger.instance.error('getStockValuation error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not compute stock valuation: ${e.toString()}'));
    }
  }

  @override
  Future<Result<void>> clearAllInventoryData() async {
    try {
      await _dao.clearAllInventoryData();
      return const Success(null);
    } catch (e, st) {
      await AppLogger.instance.error('clearAllInventoryData error', error: e, stack: st);
      return Failure(DatabaseFailure('Could not clear inventory data: ${e.toString()}'));
    }
  }
}
