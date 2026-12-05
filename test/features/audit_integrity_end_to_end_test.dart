import 'dart:io';

import 'package:classkhata/core/constants/app_constants.dart';
import 'package:classkhata/core/database/app_database.dart';
import 'package:classkhata/core/money/money.dart';
import 'package:classkhata/core/security/audit_chain.dart';
import 'package:classkhata/features/fees/data/datasources/fee_dao.dart';
import 'package:classkhata/features/finance/data/datasources/finance_dao.dart';
import 'package:classkhata/features/inventory/data/datasources/inventory_dao.dart';
import 'package:classkhata/features/payroll/data/datasources/payroll_dao.dart';
import 'package:classkhata/features/reports/data/repositories/reports_repository_impl.dart';
import 'package:classkhata/features/reports/domain/entities/report_entities.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FeeDao feeDao;
  late FinanceDao financeDao;
  late PayrollDao payrollDao;
  late InventoryDao inventoryDao;
  late ReportsRepositoryImpl reportsRepo;
  late int adminId;
  late int sessionId;
  late int courseId;
  late int batchId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    feeDao = FeeDao(db);
    financeDao = FinanceDao(db);
    payrollDao = PayrollDao(db);
    inventoryDao = InventoryDao(db);
    reportsRepo = ReportsRepositoryImpl(db);

    adminId = await db.into(db.usersTable).insert(
          UsersTableCompanion.insert(
            name: 'Admin User',
            email: 'admin@school.local',
            passwordHash: 'hash',
            role: 'admin',
          ),
        );

    sessionId = await db.into(db.academicSessionsTable).insert(
          AcademicSessionsTableCompanion.insert(
            name: '2026-2027',
            startDate: DateTime(2026),
            endDate: DateTime(2026, 12, 31),
          ),
        );

    courseId = await db.into(db.coursesTable).insert(
          CoursesTableCompanion.insert(
            code: const Value('G9'),
            name: 'Grade 9',
          ),
        );

    batchId = await db.into(db.batchesTable).insert(
          BatchesTableCompanion.insert(
            sessionId: sessionId,
            courseId: courseId,
            name: 'Grade 9 - Section A',
            monthlyFeePaisa: const Value(500000), // Rs. 5,000
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  test('Money.fromRupees avoids IEEE-754 truncation while truncating excess fractional paisa', () {
    expect(Money.fromRupees(19.99).paisa, equals(1999));
    expect(Money.fromRupees(35.85).paisa, equals(3585));
    expect(Money.fromRupees(10.009).paisa, equals(1000));
  });

  test('AppDatabase.seedExpenseDefaults seeds default categories idempotently', () async {
    final cats = await financeDao.getCategories();
    expect(cats.length, greaterThanOrEqualTo(5));
    await db.seedExpenseDefaults();
    final catsAfterSecondSeed = await financeDao.getCategories();
    expect(catsAfterSecondSeed.length, equals(cats.length));
  });

  test('FeeDao 3-month voucher generation avoids quadratic carry-forward and allows cancelled regeneration', () async {
    final studentId = await db.into(db.studentsTable).insert(
          StudentsTableCompanion.insert(
            rollNumber: 'STD-001',
            batchId: batchId,
            name: 'Hamza Tariq',
            guardianPhone: '03001234567',
          ),
        );

    // Month 1 (Rs. 5,000 due)
    await feeDao.generateBatchVouchers(
      batchId: batchId,
      monthYear: '2026-01',
      dueDate: DateTime(2026, 1, 10),
      createdBy: adminId,
    );
    // Month 2 (Rs. 5,000 base + Rs. 5,000 unpaid M1 = Rs. 10,000 total due)
    await feeDao.generateBatchVouchers(
      batchId: batchId,
      monthYear: '2026-02',
      dueDate: DateTime(2026, 2, 10),
      createdBy: adminId,
    );
    // Month 3 (Rs. 5,000 base + Rs. 5,000 M1 + Rs. 5,000 M2 = Rs. 15,000 total due, NOT 20,000!)
    await feeDao.generateBatchVouchers(
      batchId: batchId,
      monthYear: '2026-03',
      dueDate: DateTime(2026, 3, 10),
      createdBy: adminId,
    );

    final m3 = (await feeDao.getVouchers(studentId: studentId, monthYear: '2026-03')).single;
    expect(m3.carryForwardPaisa, equals(1000000)); // Rs. 10,000 carry-forward
    expect(m3.totalDuePaisa, equals(1500000)); // Rs. 15,000 total due

    // Cancel Month 3 and verify regeneration is allowed with -R1 suffix and collection on cancelled rejects
    await (db.update(db.feeVouchersTable)..where((t) => t.id.equals(m3.id))).write(
      const FeeVouchersTableCompanion(status: Value('cancelled')),
    );
    await expectLater(
      feeDao.collectFeeTransaction(
        voucherId: m3.id,
        studentId: studentId,
        amountPaisa: 100000,
        paymentMode: 'hand_cash',
        createdBy: adminId,
      ),
      throwsStateError,
    );

    final regenCount = await feeDao.generateBatchVouchers(
      batchId: batchId,
      monthYear: '2026-03',
      dueDate: DateTime(2026, 3, 10),
      createdBy: adminId,
    );
    expect(regenCount, equals(1));
  });

  test('FinanceDao Day Closing counts hand_cash fees & cash POS sales, and excludes reversed payments', () async {
    final studentId = await db.into(db.studentsTable).insert(
          StudentsTableCompanion.insert(
            rollNumber: 'STD-002',
            batchId: batchId,
            name: 'Sara Ali',
            guardianPhone: '03009998887',
          ),
        );
    await feeDao.generateBatchVouchers(
      batchId: batchId,
      monthYear: '2026-04',
      dueDate: DateTime(2026, 4, 10),
      createdBy: adminId,
    );
    final voucher = (await feeDao.getVouchers(studentId: studentId, monthYear: '2026-04')).single;

    // Collect Rs. 3,000 in 'hand_cash' (valid) and also reject overpayment > Rs. 5,000
    await expectLater(
      feeDao.collectFeeTransaction(
        voucherId: voucher.id,
        studentId: studentId,
        amountPaisa: 600000,
        paymentMode: 'hand_cash',
        createdBy: adminId,
      ),
      throwsStateError,
    );
    await feeDao.collectFeeTransaction(
      voucherId: voucher.id,
      studentId: studentId,
      amountPaisa: 300000,
      paymentMode: 'hand_cash',
      createdBy: adminId,
    );

    // Collect Rs. 1,000 then reverse it — MUST NOT be counted in Day Closing or P&L
    final revCollection = await feeDao.collectFeeTransaction(
      voucherId: voucher.id,
      studentId: studentId,
      amountPaisa: 100000,
      paymentMode: 'hand_cash',
      createdBy: adminId,
    );
    await (db.update(db.paymentsTable)..where((t) => t.id.equals(revCollection.payment.id))).write(
      PaymentsTableCompanion(reversedAt: Value(DateTime.now())),
    );

    // Insert an Udhar recovery cash inflow that MUST appear in P&L Store Revenue
    await db.into(db.cashBookEntriesTable).insert(
          CashBookEntriesTableCompanion.insert(
            entryType: 'inflow',
            category: 'inventory_sale_udhar_recovery',
            amountPaisa: 50000, // Rs. 500
            description: 'Udhar recovery',
            paymentMode: const Value('cash'),
            createdBy: Value(adminId),
          ),
        );

    final closing = await financeDao.performDayClosingTransaction(
      date: DateTime.now(),
      openingCashPaisa: 0,
      actualCashPaisa: 350000,
      closedBy: adminId,
    );
    expect(closing.totalReceiptsPaisa, equals(350000)); // 3000 hand_cash fee + 500 cash udhar recovery

    final pnlRes = await reportsRepo.buildReport(
      ReportFilter(
        reportType: ReportType.profitLossSummary,
        startDate: DateTime(2020),
        endDate: DateTime(2030),
      ),
    );
    expect(pnlRes.isSuccess, isTrue);
    final pnl = pnlRes.valueOrThrow;
    expect(pnl.summaryMetrics['Gross Revenue'], equals(const Money.fromPaisa(350000).format()));
  });

  test('ReportsRepositoryImpl Audit Log verifies full >505 chain and Excel export produces readable xlsx', () async {
    String prevHash = AppConstants.auditChainGenesisHash;
    for (int i = 1; i <= 505; i++) {
      final ts = DateTime(2026, 1, 1, 9, 0, i);
      final hash = computeAuditHash(
        action: 'TEST_ACTION_$i',
        entityType: 'system',
        entityId: i.toString(),
        userId: adminId,
        createdAt: ts,
        details: 'Event $i',
        previousHash: prevHash,
      );
      await db.into(db.auditLogTable).insert(
            AuditLogTableCompanion.insert(
              action: 'TEST_ACTION_$i',
              entityType: 'system',
              entityId: Value(i.toString()),
              userId: adminId,
              createdAt: Value(ts),
              details: Value('Event $i'),
              previousHash: prevHash,
              entryHash: hash,
            ),
          );
      prevHash = hash;
    }

    final auditRes = await reportsRepo.buildReport(
      ReportFilter(
        reportType: ReportType.auditLog,
        startDate: DateTime(2020),
        endDate: DateTime(2030),
      ),
    );
    expect(auditRes.isSuccess, isTrue);
    final report = auditRes.valueOrThrow;
    expect(report.summaryMetrics['Chain Integrity'], equals('VERIFIED (Intact)'));
    expect(report.summaryMetrics['Total Events'], equals('505'));
    expect(report.rows.length, equals(500));

    final tmpDir = await Directory.systemTemp.createTemp('classkhata_excel_test_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    final excelRes = await reportsRepo.exportToExcel(report, targetDirectory: tmpDir.path);
    expect(excelRes.isSuccess, isTrue);
    final outFile = File(excelRes.valueOrThrow);
    expect(await outFile.exists(), isTrue);
    final decoded = Excel.decodeBytes(await outFile.readAsBytes());
    expect(decoded.sheets.containsKey('ClassKhata_Report'), isTrue);
    expect(decoded.sheets['ClassKhata_Report']!.rows.length, greaterThan(500));
  });

  test('PayrollDao clamps advance recovery cleanly on heavy deductions and blocks double payment', () async {
    final staffId = await payrollDao.insertStaff(
      StaffMembersTableCompanion.insert(
        staffCode: 'STF-0001',
        name: 'Bilal Raza',
        phone: '03007776665',
        designation: 'Teacher',
      ),
    );
    await payrollDao.setSalaryStructure(
      SalaryStructuresTableCompanion.insert(
        staffId: staffId,
        baseAmountPaisa: const Value(5000000), // Rs. 50,000
        allowancesPaisa: const Value(0),
        deductionsPaisa: const Value(4800000), // Rs. 48,000 deduction -> only Rs. 2,000 available!
        isActive: const Value(true),
      ),
    );
    await payrollDao.insertAdvance(
      StaffAdvancesTableCompanion.insert(
        staffId: staffId,
        amountPaisa: 1000000, // Rs. 10,000 advance
        remainingPaisa: 1000000,
        createdBy: Value(adminId),
      ),
    );

    final count = await payrollDao.runMonthlyPayrollTransaction(
      monthYear: '2026-05',
      createdBy: adminId,
    );
    expect(count, equals(1));

    final runs = await payrollDao.getPayrollRuns(monthYear: '2026-05');
    final run = runs.single;
    expect(run.advanceRecoveryPaisa, equals(200000)); // Recovered only Rs. 2,000 (not 10,000!)
    expect(run.netSalaryPaisa, equals(0));

    final adv = (await payrollDao.getStaffAdvances(staffId: staffId)).single;
    expect(adv.remainingPaisa, equals(800000)); // Remaining Rs. 8,000 preserved cleanly!

    await payrollDao.paySalaryTransaction(
      payrollRunId: run.id,
      paymentMode: 'hand_cash',
      paidBy: adminId,
    );
    await expectLater(
      payrollDao.paySalaryTransaction(
        payrollRunId: run.id,
        paymentMode: 'hand_cash',
        paidBy: adminId,
      ),
      throwsStateError,
    );
  });

  test('InventoryDao blocks negative stock, logs net POS cash without change inflation, and FIFO-pays supplier bills',
      () async {
    final catId = await db.into(db.inventoryCategoriesTable).insert(
          InventoryCategoriesTableCompanion.insert(name: 'Books'),
        );
    final itemId = await db.into(db.inventoryItemsTable).insert(
          InventoryItemsTableCompanion.insert(
            categoryId: catId,
            name: 'Science Workbook',
            quantityOnHand: const Value(5),
            unitCostPaisa: const Value(20000),
            sellingPricePaisa: const Value(30000),
            createdBy: Value(adminId),
          ),
        );

    // Reject negative stock sale
    await expectLater(
      inventoryDao.recordSaleTransaction(
        saleNumber: 'POS-FAIL-1',
        customerName: 'Walk-in',
        totalAmountPaisa: 180000,
        netAmountPaisa: 180000,
        paidAmountPaisa: 180000,
        items: [(itemId: itemId, quantity: 6, unitCostPaisa: 20000, unitPricePaisa: 30000)],
        createdBy: adminId,
      ),
      throwsStateError,
    );

    // Valid sale with Rs. 1,000 note tendered for Rs. 600 bill (Rs. 400 change due)
    await inventoryDao.recordSaleTransaction(
      saleNumber: 'POS-OK-1',
      customerName: 'Walk-in',
      totalAmountPaisa: 60000,
      netAmountPaisa: 60000,
      paidAmountPaisa: 100000,
      changeAmountPaisa: 40000,
      paymentMode: 'cash',
      items: [(itemId: itemId, quantity: 2, unitCostPaisa: 20000, unitPricePaisa: 30000)],
      createdBy: adminId,
    );
    final cbEntries = await db.select(db.cashBookEntriesTable).get();
    final saleCb = cbEntries.where((e) => e.category == 'inventory_sale').single;
    expect(saleCb.amountPaisa, equals(60000)); // Net cash retained = Rs. 600 (NOT 1,000!)

    // Supplier Udhar purchase + FIFO bill payment allocation
    final supId = await db.into(db.suppliersTable).insert(
          SuppliersTableCompanion.insert(name: 'Stationery Mart'),
        );
    await inventoryDao.recordPurchaseTransaction(
      purchaseNumber: 'PUR-001',
      supplierId: supId,
      items: [(itemId: itemId, quantity: 10, unitCostPaisa: 20000)],
      paidAmountPaisa: 50000, // Paid Rs. 500 of Rs. 2,000
      paymentMode: 'cash',
      createdBy: adminId,
    );
    await inventoryDao.recordSupplierPaymentTransaction(
      supplierId: supId,
      amountPaisa: 150000, // Settle remaining Rs. 1,500
      paymentMode: 'cash',
      createdBy: adminId,
    );

    final purchaseRow = (await db.select(db.purchasesTable).get()).single;
    expect(purchaseRow.paidAmountPaisa, equals(200000)); // Bill paidAmountPaisa updated FIFO!
    final supplier = await inventoryDao.getSupplierById(supId);
    expect(supplier.currentBalancePaisa, equals(0));
  });
}
