import 'dart:io';

import 'package:classkhata/app/providers.dart';
import 'package:classkhata/core/database/app_database.dart';
import 'package:classkhata/features/licensing/data/licensing_repository_impl.dart';
import 'package:classkhata/features/licensing/presentation/providers/licensing_providers.dart';
import 'package:classkhata/features/licensing/presentation/widgets/license_gate.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';

import 'test_license_helper.dart';

void main() {
  late ({RSAPublicKey publicKey, RSAPrivateKey privateKey}) testKeys;

  setUpAll(() {
    testKeys = generateTestRsaKeyPair();
  });

  testWidgets(
      'LicenseGate blocks all features after 7-day expiry, displays Device ID, and unlocks on key activation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late AppDatabase db;
    late Directory tempDir;
    late LicensingRepositoryImpl repo;

    // Seed expired trial using real SQLite + disk anchor inside runAsync
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tempDir = await Directory.systemTemp.createTemp('ck_gate_widget_');
      repo = LicensingRepositoryImpl(
        db,
        mockMachineId: 'TEST-DEVICE-001',
        overrideStorageDir: tempDir,
        overridePublicKey: testKeys.publicKey,
      );
      final eightDaysAgo = DateTime.now().subtract(const Duration(days: 8));
      await repo.getLicenseInfo(overrideNow: eightDaysAgo);
    });

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        licensingRepositoryProvider.overrideWithValue(repo),
      ],
    );

    addTearDown(() async {
      container.dispose();
      await tester.runAsync(() async {
        await db.close();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });
    });

    await tester.runAsync(() async {
      await container.read(licenseInfoProvider.future);
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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
    expect(find.text(repo.machineId), findsOneWidget);
    expect(find.text('Copy Device ID'), findsOneWidget);

    // Paste valid key generated for this exact Device ID and tap Activate
    final validKey = generateTestSignedLicenseKey(
      privateKey: testKeys.privateKey,
      machineId: repo.machineId,
      academyName: 'Greenfield Grammar School',
    );
    await tester.enterText(find.byType(TextField).first, validKey);
    await tester.tap(find.text('Activate License'));
    await tester.pump();
    await tester.runAsync(() async {
      // Wait for async RSA activation + invalidated licenseInfoProvider reload (generous CI timeout)
      for (var i = 0; i < 400; i++) {
        final ctrlVal = container.read(licenseControllerProvider).valueOrNull;
        final infoVal = container.read(licenseInfoProvider).valueOrNull;
        if (ctrlVal != null && ctrlVal.isActivated && infoVal != null && infoVal.isActivated) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      await container.read(licenseInfoProvider.future);
    });
    await tester.pumpAndSettle();

    // App unlocks immediately
    expect(find.text('ALL SCHOOL FEATURES UNLOCKED'), findsOneWidget);
    expect(find.text('7-Day Free Trial Ended — Activation Required'), findsNothing);
  });
}
