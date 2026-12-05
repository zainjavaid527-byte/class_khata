/// Main Drift database with SQLite3MultipleCiphers encryption.
///
/// The encryption key is retrieved from the Windows Credential Store
/// via [KeyStore] and passed to the database via the PRAGMA key.
/// All migrations are versioned and tested.
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';
import '../logging/app_logger.dart';
import '../security/key_store.dart';
import 'tables/academic_tables.dart';
import 'tables/core_tables.dart';
import 'tables/fee_tables.dart';
import 'tables/finance_tables.dart';
import 'tables/inventory_tables.dart';
import 'tables/payroll_tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    UsersTable,
    RecoveryKeysTable,
    AcademyProfileTable,
    LicenseStateTable,
    AuditLogTable,
    SettingsTable,
    BackupsMetaTable,
    ApprovalRequestsTable,
    AcademicSessionsTable,
    CoursesTable,
    BatchesTable,
    FamiliesTable,
    StudentsTable,
    FeeStructuresTable,
    ReceiptCountersTable,
    FeeVouchersTable,
    ReceiptsTable,
    PaymentsTable,
    ExpenseCategoriesTable,
    ExpensesTable,
    CashBookEntriesTable,
    DayClosingsTable,
    StaffMembersTable,
    SalaryStructuresTable,
    PayrollRunsTable,
    StaffAdvancesTable,
    BrandsTable,
    InventoryCategoriesTable,
    InventorySubCategoriesTable,
    InventoryItemsTable,
    InventoryMovementsTable,
    StockTakesTable,
    SuppliersTable,
    SupplierLedgerTable,
    PurchasesTable,
    PurchaseItemsTable,
    SalesTable,
    SaleItemsTable,
    ItemIssuancesTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(super.e);

  @visibleForTesting
  AppDatabase.forTesting(super.executor);

  /// Opens the encrypted database. Must be called after [KeyStore] is ready.
  static Future<AppDatabase> open() async {
    final dbKey = await _getDbKey();
    final dbFile = await _dbFile();

    await AppLogger.instance.info('Opening database at ${dbFile.path}');

    final executor = NativeDatabase.createInBackground(
      dbFile,
      setup: (rawDb) {
        // Apply the encryption key via SQLite3MultipleCiphers PRAGMA.
        // This must be the first statement executed on the connection.
        rawDb.execute("PRAGMA key = '$dbKey';");
        // Use WAL mode for better concurrency and crash safety.
        rawDb.execute('PRAGMA journal_mode = WAL;');
        // Enforce foreign key constraints.
        rawDb.execute('PRAGMA foreign_keys = ON;');
      },
    );

    return AppDatabase._(executor);
  }

  @override
  int get schemaVersion => AppConstants.dbSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await AppLogger.instance.info('Creating database schema v$schemaVersion');
          await m.createAll();
          await seedDefaults();
        },
        onUpgrade: (m, from, to) async {
          await AppLogger.instance.info('Migrating database from v$from to v$to');
          if (from < 2) {
            Future<bool> hasTable(String name) async {
              final rows = await customSelect(
                "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
                variables: [Variable.withString(name)],
              ).get();
              return rows.isNotEmpty;
            }

            Future<bool> hasColumn(String table, String column) async {
              final cols = await customSelect('PRAGMA table_info($table);').get();
              return cols.any((r) => r.read<String>('name') == column);
            }

            if (!await hasTable('suppliers')) await m.createTable(suppliersTable);
            if (!await hasTable('supplier_ledger')) await m.createTable(supplierLedgerTable);
            if (!await hasTable('purchases')) await m.createTable(purchasesTable);
            if (!await hasTable('purchase_items')) await m.createTable(purchaseItemsTable);
            if (!await hasTable('item_issuances')) await m.createTable(itemIssuancesTable);
            if (!await hasTable('brands')) await m.createTable(brandsTable);
            if (!await hasTable('inventory_sub_categories')) await m.createTable(inventorySubCategoriesTable);
            if (!await hasTable('sales')) await m.createTable(salesTable);
            if (!await hasTable('sale_items')) await m.createTable(saleItemsTable);

            if (!await hasColumn('inventory_items', 'selling_price_paisa')) {
              await m.addColumn(inventoryItemsTable, inventoryItemsTable.sellingPricePaisa);
            }
            if (!await hasColumn('inventory_items', 'brand_id')) {
              await m.addColumn(inventoryItemsTable, inventoryItemsTable.brandId);
            }
            if (!await hasColumn('inventory_items', 'sub_category_id')) {
              await m.addColumn(inventoryItemsTable, inventoryItemsTable.subCategoryId);
            }
            if (!await hasColumn('inventory_items', 'item_code')) {
              await m.addColumn(inventoryItemsTable, inventoryItemsTable.itemCode);
            }
            await seedInventoryDefaults();
            await seedExpenseDefaults();
          }
        },
        beforeOpen: (details) async {
          if (details.wasCreated) {
            await AppLogger.instance.info('Database created fresh.');
          }
          // Ensure expense categories exist even on older pre-seeded DBs
          await seedExpenseDefaults();
          // Run integrity check on every open
          await _runIntegrityCheck();
        },
      );

  /// Seeds initial settings and defaults on first run or database reset.
  Future<void> seedDefaults() async {
    // Language default: English
    await into(settingsTable).insert(
      SettingsTableCompanion.insert(key: 'language', value: 'en'),
    );
    // Theme default: light
    await into(settingsTable).insert(
      SettingsTableCompanion.insert(key: 'theme', value: 'light'),
    );
    // Auto-lock: enabled
    await into(settingsTable).insert(
      SettingsTableCompanion.insert(key: 'auto_lock_enabled', value: 'true'),
    );
    // Auto-backup: enabled
    await into(settingsTable).insert(
      SettingsTableCompanion.insert(key: 'auto_backup_enabled', value: 'true'),
    );

    await seedExpenseDefaults();
    await seedInventoryDefaults();
  }

  /// Seeds default school expense categories so recording expenses works out of the box.
  Future<void> seedExpenseDefaults() async {
    final existing = await select(expenseCategoriesTable).get();
    if (existing.isEmpty) {
      const defaults = [
        ('Utilities & Bills', 'Electricity, internet, gas, water bills'),
        ('Maintenance & Repairs', 'Campus repairs, plumbing, electrical & furniture'),
        ('Office & Stationery', 'Printing paper, toners, admin supplies'),
        ('Transport & Fuel', 'School van fuel & vehicle maintenance'),
        ('Events & Miscellaneous', 'Functions, hospitality & general campus expenses'),
      ];
      for (final (name, desc) in defaults) {
        await into(expenseCategoriesTable).insert(
          ExpenseCategoriesTableCompanion.insert(
            name: name,
            description: Value(desc),
          ),
        );
      }
    }
  }

  /// Seeds standard professional Brands, Categories, and Sub-Categories.
  Future<void> seedInventoryDefaults() async {
    final existingBrands = await select(brandsTable).get();
    if (existingBrands.isEmpty) {
      final defaultBrands = [
        'Oxford University Press',
        'Punjab Curriculum & Textbook Board (PCTB)',
        'Dollar Stationery',
        'Piano (Sayyed Engineers)',
        'Bahadur Pens',
        'Dux Stationery',
        'Camlin',
        'Kangaro',
        'Generic / School Custom',
      ];
      for (final b in defaultBrands) {
        await into(brandsTable).insert(
          BrandsTableCompanion.insert(name: b),
        );
      }
    }

    final existingCats = await select(inventoryCategoriesTable).get();
    if (existingCats.isEmpty) {
      final categoryTree = <String, List<String>>{
        'Books & Syllabus': [
          'Pre-School & KG',
          'Primary Wing (Class 1-5)',
          'Middle Wing (Class 6-8)',
          'Matric Wing (Class 9-10)',
          'O / A Levels',
        ],
        'Stationery': [
          'Pens, Pencils & Markers',
          'Notebooks & Registers',
          'Geometry & Math Instruments',
          'Sharpeners, Erasers & Rulers',
          'Exam Boards, Pouches & Files',
        ],
        'Uniforms & Badges': [
          'Summer Uniform Sets',
          'Winter Sweaters & Blazers',
          'School Ties, Badges & Belts',
          'Socks, Caps & Scarves',
          'Sports Kits & Tracksuits',
        ],
        'Art, Craft & Lab': [
          'Drawing Books & Color Sets',
          'Science Lab Consumables',
          'Craft Sheets, Clay & Adhesives',
        ],
        'Exam & Office Supplies': [
          'Student Answer Sheets & Copies',
          'Roll Number Slips & Folders',
          'Certificate & Award Covers',
        ],
      };

      for (final entry in categoryTree.entries) {
        final catId = await into(inventoryCategoriesTable).insert(
          InventoryCategoriesTableCompanion.insert(name: entry.key),
        );
        for (final sub in entry.value) {
          await into(inventorySubCategoriesTable).insert(
            InventorySubCategoriesTableCompanion.insert(
              categoryId: catId,
              name: sub,
            ),
          );
        }
      }
    }
  }

  Future<void> _runIntegrityCheck() async {
    try {
      final result = await customSelect('PRAGMA integrity_check;').get();
      final status = result.first.read<String>('integrity_check');
      if (status != 'ok') {
        await AppLogger.instance.critical('Database integrity check failed: $status');
      } else {
        await AppLogger.instance.info('Database integrity check: ok');
      }
    } catch (e, st) {
      await AppLogger.instance.critical('Integrity check error', error: e, stack: st);
    }
  }

  static Future<String> _getDbKey() async {
    final result = await KeyStore.instance.getOrCreateDbKey();
    return result.fold(
      onSuccess: (key) => key,
      onFailure: (f) => throw Exception('Cannot retrieve DB key: ${f.message}'),
    );
  }

  static Future<File> _dbFile() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, AppConstants.dbFileName));
  }
}
