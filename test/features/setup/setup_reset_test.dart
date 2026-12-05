import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:classkhata/core/database/app_database.dart';
import 'package:classkhata/core/security/password_hasher.dart';
import 'package:classkhata/features/setup/data/datasources/setup_dao.dart';
import 'package:classkhata/features/setup/data/repositories/setup_repository_impl.dart';
import 'package:classkhata/features/setup/domain/entities/setup_data.dart';
import 'package:classkhata/features/setup/domain/usecases/setup_usecases.dart';

void main() {
  late AppDatabase db;
  late SetupDao dao;
  late SetupRepositoryImpl repository;
  late RunSetupUseCase runSetup;
  late CheckSetupUseCase checkSetup;
  late ResetDatabaseUseCase resetDatabase;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await PasswordHasher.instance.initialize();
  });

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dao = SetupDao(db);
    repository = SetupRepositoryImpl(dao);
    runSetup = RunSetupUseCase(repository);
    checkSetup = CheckSetupUseCase(repository);
    resetDatabase = ResetDatabaseUseCase(repository);
  });

  tearDown(() async {
    await db.close();
  });

  test('ResetDatabaseUseCase clears all data and allows re-running setup', () async {
    // 1. Initial check - not setup
    final initialCheck = await checkSetup();
    expect(initialCheck.valueOrThrow, isFalse);

    // 2. Run setup
    final setupResult = await runSetup(
      const SetupData(
        academyName: 'Test Academy',
        adminName: 'Admin User',
        adminEmail: 'admin@test.com',
        adminPassword: 'Password@123',
      ),
    );
    expect(setupResult.isSuccess, isTrue);

    // 3. Check is now true
    final afterSetupCheck = await checkSetup();
    expect(afterSetupCheck.valueOrThrow, isTrue);

    // 4. Re-running setup without reset is blocked
    final blockedResult = await runSetup(
      const SetupData(
        academyName: 'Another Academy',
        adminName: 'Another Admin',
        adminEmail: 'another@test.com',
        adminPassword: 'Password@123',
      ),
    );
    expect(blockedResult.isFailure, isTrue);

    // 5. Reset database
    final resetResult = await resetDatabase();
    expect(resetResult.isSuccess, isTrue);

    // 6. Check is false again
    final afterResetCheck = await checkSetup();
    expect(afterResetCheck.valueOrThrow, isFalse);

    // 7. Setup can now be completed cleanly as a fresh first-time user
    final secondSetupResult = await runSetup(
      const SetupData(
        academyName: 'Fresh Academy',
        adminName: 'New Admin',
        adminEmail: 'newadmin@test.com',
        adminPassword: 'Password@123',
      ),
    );
    expect(secondSetupResult.isSuccess, isTrue);
  });
}
