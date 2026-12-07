import 'package:classkhata/core/errors/failures.dart';
import 'package:classkhata/features/licensing/domain/entities/license_entities.dart';
import 'package:classkhata/features/licensing/domain/repositories/licensing_repository.dart';
import 'package:classkhata/features/licensing/presentation/providers/licensing_providers.dart';
import 'package:classkhata/features/licensing/presentation/widgets/license_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLicensingRepository implements LicensingRepository {
  LicenseInfo _current = LicenseInfo(
    status: LicenseStatus.expired,
    machineId: 'CK-TEST-1111-2222',
    trialStartedAt: DateTime(2026, 11, 1),
    daysRemaining: 0,
    alertMessage: '7-Day free trial has expired.',
  );

  @override
  Future<Result<LicenseInfo>> getLicenseInfo({DateTime? overrideNow}) async {
    return Success(_current);
  }

  @override
  Future<Result<LicenseInfo>> activateLicense(String licenseKeyToken) async {
    if (licenseKeyToken.trim() != 'VALID-TEST-KEY') {
      return const Failure(ValidationFailure('Invalid activation key for this Device ID.'));
    }
    _current = LicenseInfo(
      status: LicenseStatus.active,
      machineId: _current.machineId,
      trialStartedAt: _current.trialStartedAt,
      daysRemaining: 9999,
      academyName: 'Greenfield Grammar School',
      licenseKey: licenseKeyToken.trim(),
      activatedAt: DateTime(2026, 12, 1),
    );
    return Success(_current);
  }

  @override
  Future<Result<bool>> canPerformFinancialWrites() async {
    return Success(_current.canPerformFinancialWrites);
  }
}

void main() {
  testWidgets(
      'LicenseGate blocks all features after 7-day expiry, displays Device ID, and unlocks on key activation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeRepo = _FakeLicensingRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          licensingRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: LicenseGate(
            child: Scaffold(
              body: Center(child: Text('ALL SCHOOL FEATURES UNLOCKED')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Features must be completely closed and Device ID shown
    expect(find.text('ALL SCHOOL FEATURES UNLOCKED'), findsNothing);
    expect(find.text('7-Day Free Trial Ended — Activation Required'), findsOneWidget);
    expect(find.text('CK-TEST-1111-2222'), findsOneWidget);
    expect(find.text('Copy Device ID'), findsOneWidget);

    // Invalid key shows error and keeps features locked
    await tester.enterText(find.byType(TextField).first, 'WRONG-KEY');
    await tester.tap(find.text('Activate License'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid activation key'), findsOneWidget);
    expect(find.text('ALL SCHOOL FEATURES UNLOCKED'), findsNothing);

    // Valid key unlocks all features immediately
    await tester.enterText(find.byType(TextField).first, 'VALID-TEST-KEY');
    await tester.tap(find.text('Activate License'));
    await tester.pumpAndSettle();

    expect(find.text('ALL SCHOOL FEATURES UNLOCKED'), findsOneWidget);
    expect(find.text('7-Day Free Trial Ended — Activation Required'), findsNothing);
  });
}
