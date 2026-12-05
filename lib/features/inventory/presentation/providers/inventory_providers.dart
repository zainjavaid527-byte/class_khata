/// Riverpod providers for Inventory management.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/providers.dart';
import '../../data/datasources/inventory_dao.dart';
import '../../data/repositories/inventory_repository_impl.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../domain/usecases/inventory_usecases.dart';

final inventoryDaoProvider = Provider<InventoryDao>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return InventoryDao(db);
});

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  final dao = ref.watch(inventoryDaoProvider);
  return InventoryRepositoryImpl(dao);
});

// ---------------------------------------------------------------------------
// Use Case Providers
// ---------------------------------------------------------------------------

final createInventoryItemUseCaseProvider = Provider<CreateInventoryItemUseCase>((ref) {
  return CreateInventoryItemUseCase(ref.watch(inventoryRepositoryProvider));
});

final updateInventoryItemUseCaseProvider = Provider<UpdateInventoryItemUseCase>((ref) {
  return UpdateInventoryItemUseCase(ref.watch(inventoryRepositoryProvider));
});

final deleteInventoryItemUseCaseProvider = Provider<DeleteInventoryItemUseCase>((ref) {
  return DeleteInventoryItemUseCase(ref.watch(inventoryRepositoryProvider));
});

final createBrandUseCaseProvider = Provider<CreateBrandUseCase>((ref) {
  return CreateBrandUseCase(ref.watch(inventoryRepositoryProvider));
});

final deleteBrandUseCaseProvider = Provider<DeleteBrandUseCase>((ref) {
  return DeleteBrandUseCase(ref.watch(inventoryRepositoryProvider));
});

final createCategoryUseCaseProvider = Provider<CreateCategoryUseCase>((ref) {
  return CreateCategoryUseCase(ref.watch(inventoryRepositoryProvider));
});

final deleteCategoryUseCaseProvider = Provider<DeleteCategoryUseCase>((ref) {
  return DeleteCategoryUseCase(ref.watch(inventoryRepositoryProvider));
});

final createSubCategoryUseCaseProvider = Provider<CreateSubCategoryUseCase>((ref) {
  return CreateSubCategoryUseCase(ref.watch(inventoryRepositoryProvider));
});

final deleteSubCategoryUseCaseProvider = Provider<DeleteSubCategoryUseCase>((ref) {
  return DeleteSubCategoryUseCase(ref.watch(inventoryRepositoryProvider));
});

final recordSaleUseCaseProvider = Provider<RecordSaleUseCase>((ref) {
  return RecordSaleUseCase(ref.watch(inventoryRepositoryProvider));
});

final recordCustomerUdharPaymentUseCaseProvider = Provider<RecordCustomerUdharPaymentUseCase>((ref) {
  return RecordCustomerUdharPaymentUseCase(ref.watch(inventoryRepositoryProvider));
});

final recordStockMovementUseCaseProvider = Provider<RecordStockMovementUseCase>((ref) {
  return RecordStockMovementUseCase(ref.watch(inventoryRepositoryProvider));
});

final recordPurchaseUseCaseProvider = Provider<RecordPurchaseUseCase>((ref) {
  return RecordPurchaseUseCase(ref.watch(inventoryRepositoryProvider));
});

final issueItemUseCaseProvider = Provider<IssueItemUseCase>((ref) {
  return IssueItemUseCase(ref.watch(inventoryRepositoryProvider));
});

final recordSupplierPaymentUseCaseProvider = Provider<RecordSupplierPaymentUseCase>((ref) {
  return RecordSupplierPaymentUseCase(ref.watch(inventoryRepositoryProvider));
});

final stockReconciliationUseCaseProvider = Provider<StockReconciliationUseCase>((ref) {
  return StockReconciliationUseCase(ref.watch(inventoryRepositoryProvider));
});

final getStockValuationUseCaseProvider = Provider<GetStockValuationUseCase>((ref) {
  return GetStockValuationUseCase(ref.watch(inventoryRepositoryProvider));
});

final clearAllInventoryDataUseCaseProvider = Provider<ClearAllInventoryDataUseCase>((ref) {
  return ClearAllInventoryDataUseCase(ref.watch(inventoryRepositoryProvider));
});

// ---------------------------------------------------------------------------
// Brands, Categories & Sub-Categories Query Providers
// ---------------------------------------------------------------------------

final brandsProvider = FutureProvider<List<Brand>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getBrands();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final inventoryCategoriesProvider = FutureProvider<List<InventoryCategory>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getCategories();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final inventorySubCategoriesProvider = FutureProvider.family<List<InventorySubCategory>, int?>((ref, categoryId) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSubCategories(categoryId: categoryId);
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final allSubCategoriesProvider = FutureProvider<List<InventorySubCategory>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSubCategories();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

// ---------------------------------------------------------------------------
// Items Catalog Query Providers
// ---------------------------------------------------------------------------

final inventoryFilterCategoryProvider = StateProvider<int?>((ref) => null);
final inventoryFilterSubCategoryProvider = StateProvider<int?>((ref) => null);
final inventoryFilterBrandProvider = StateProvider<int?>((ref) => null);
final inventoryFilterLowStockProvider = StateProvider<bool>((ref) => false);

/// Unfiltered list of all catalog items.
/// Used in Purchases, POS Sales, Issuances, and Stock Movements so items are never hidden by page filters.
final allInventoryItemsProvider = FutureProvider<List<InventoryItem>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getItems();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

/// Filtered catalog items for the Stock & Catalog browser tab.
final inventoryItemsProvider = FutureProvider<List<InventoryItem>>((ref) async {
  final catId = ref.watch(inventoryFilterCategoryProvider);
  final subCatId = ref.watch(inventoryFilterSubCategoryProvider);
  final brandId = ref.watch(inventoryFilterBrandProvider);
  final lowStockOnly = ref.watch(inventoryFilterLowStockProvider);
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getItems(
    categoryId: catId,
    subCategoryId: subCatId,
    brandId: brandId,
    lowStockOnly: lowStockOnly ? true : null,
  );
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final lowStockAlertsProvider = FutureProvider<List<InventoryItem>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getLowStockItems();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final inventoryMovementsProvider = FutureProvider<List<InventoryMovement>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getMovements();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

// ---------------------------------------------------------------------------
// Sales / POS Query Providers
// ---------------------------------------------------------------------------

final salesProvider = FutureProvider<List<SaleRecord>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSales();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final saleItemsProvider = FutureProvider.family<List<SaleLineItem>, int>((ref, saleId) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSaleItems(saleId);
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

// ---------------------------------------------------------------------------
// Suppliers & Purchases Query Providers
// ---------------------------------------------------------------------------

final suppliersProvider = FutureProvider<List<Supplier>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSuppliers();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final supplierLedgerProvider = FutureProvider.family<List<SupplierLedgerEntry>, int>((ref, supplierId) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getSupplierLedger(supplierId);
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final purchasesProvider = FutureProvider<List<PurchaseRecord>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getPurchases();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final purchaseItemsProvider = FutureProvider.family<List<PurchaseLineItem>, int>((ref, purchaseId) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getPurchaseItems(purchaseId);
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final itemIssuancesProvider = FutureProvider<List<ItemIssuance>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getItemIssuances();
  return res.fold(onSuccess: (list) => list, onFailure: (f) => throw Exception(f.message));
});

final stockValuationProvider = FutureProvider<StockValuationReport>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final res = await repo.getStockValuation();
  return res.fold(onSuccess: (report) => report, onFailure: (f) => throw Exception(f.message));
});
