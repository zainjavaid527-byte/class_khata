/// Enforces licensing across app routes and standalone workspaces:
/// closes all features when the 7-day trial has expired (or tampered / clock-rolled-back)
/// and displays [LicenseLockScreen] with the Device ID and key activation prompt.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/license_entities.dart';
import '../providers/licensing_providers.dart';
import 'license_lock_screen.dart';

class LicenseGate extends ConsumerWidget {
  const LicenseGate({
    super.key,
    required this.child,
    this.showSignOut = true,
  });

  final Widget child;
  final bool showSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final licenseAsync = ref.watch(licenseInfoProvider);

    return licenseAsync.when(
      data: (info) {
        if (info.isReadonly) {
          return LicenseLockScreen(
            info: info,
            showSignOut: showSignOut,
          );
        }
        return child;
      },
      loading: () => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      ),
      error: (err, _) => LicenseLockScreen(
        info: LicenseInfo(
          status: LicenseStatus.expired,
          machineId: 'UNKNOWN',
          trialStartedAt: DateTime.now(),
          daysRemaining: 0,
          alertMessage: err.toString(),
        ),
        showSignOut: showSignOut,
      ),
    );
  }
}
