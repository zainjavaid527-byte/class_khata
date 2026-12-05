import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:classkhata/core/database/app_database.dart';
import 'package:classkhata/core/money/money.dart';
import 'package:classkhata/core/security/password_hasher.dart';
import 'package:classkhata/core/security/permission_service.dart';
import 'package:classkhata/features/payroll/data/datasources/payroll_dao.dart';
import 'package:classkhata/features/payroll/data/repositories/payroll_repository_impl.dart';
import 'package:classkhata/features/payroll/domain/usecases/payroll_usecases.dart';

void main() {
  late AppDatabase db;
  late PayrollDao dao;
  late PayrollRepositoryImpl repo;
  late CreateStaffMemberUseCase createStaff;
  late RunMonthlyPayrollUseCase runPayroll;
  late PaySalaryUseCase paySalary;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await PasswordHasher.instance.initialize();
  });

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dao = PayrollDao(db);
    repo = PayrollRepositoryImpl(dao);
    createStaff = CreateStaffMemberUseCase(repo);
    runPayroll = RunMonthlyPayrollUseCase(repo);
    paySalary = PaySalaryUseCase(repo);

    // Create a user in DB with id 2 (simulating fresh setup)
    await db.into(db.usersTable).insert(
      UsersTableCompanion.insert(
        id: const drift.Value(2),
        name: 'Admin Zain',
        email: 'zain@gmail.com',
        passwordHash: 'dummy',
        role: 'admin',
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('Full payroll flow: add staff, salary structure, run payroll, pay salary', () async {
    // 1. Add staff
    final staffRes = await createStaff(
      name: 'Muhammad Ali',
      phone: '03001234567',
      designation: 'Senior Teacher',
      cnic: '35201-1234567-1',
      createdBy: 2,
    );
    expect(staffRes.isSuccess, isTrue);
    final staff = staffRes.valueOrThrow;
    expect(staff.staffCode, 'STF-0001');

    // 2. Set salary structure
    final structureRes = await repo.setSalaryStructure(
      staffId: staff.id,
      structureType: 'fixed',
      baseAmount: const Money(4500000), // Rs. 45,000
      allowances: const Money(500000),  // Rs. 5,000
      deductions: const Money(100000),  // Rs. 1,000
      createdBy: 2,
    );
    expect(structureRes.isSuccess, isTrue);

    // 3. Run monthly payroll for 2026-10
    final runRes = await runPayroll(
      userPermissions: {Permission.payrollRun},
      monthYear: '2026-10',
      createdBy: 2,
    );
    expect(runRes.isSuccess, isTrue);
    expect(runRes.valueOrThrow, 1);

    // 4. Fetch payroll runs
    final runsRes = await repo.getPayrollRuns(monthYear: '2026-10');
    expect(runsRes.isSuccess, isTrue);
    final runs = runsRes.valueOrThrow;
    expect(runs.length, 1);
    expect(runs.first.staffName, 'Muhammad Ali');
    expect(runs.first.netSalary.paisa, 4900000); // 45k + 5k - 1k = 49k
    expect(runs.first.isPaid, isFalse);

    // 5. Pay salary
    final payRes = await paySalary(
      userPermissions: {Permission.payrollRun},
      payrollRunId: runs.first.id,
      paymentMode: 'cash',
      paidBy: 2,
    );
    expect(payRes.isSuccess, isTrue);

    // 6. Check payroll runs after payment
    final paidRunsRes = await repo.getPayrollRuns(monthYear: '2026-10');
    expect(paidRunsRes.valueOrThrow.first.isPaid, isTrue);
    expect(paidRunsRes.valueOrThrow.first.paidAt, isNotNull);

    // 7. Verify cash book entry was recorded
    final cashEntries = await db.select(db.cashBookEntriesTable).get();
    expect(cashEntries.length, 1);
    expect(cashEntries.first.entryType, 'outflow');
    expect(cashEntries.first.category, 'salary');
    expect(cashEntries.first.amountPaisa, 4900000);
    expect(cashEntries.first.createdBy, 2);
  });
}
