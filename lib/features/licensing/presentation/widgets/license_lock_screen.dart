/// Full-screen activation gate displayed when the 7-day trial has expired
/// (or clock rollback / license tamper is detected) and the app is not activated.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/license_entities.dart';
import '../providers/licensing_providers.dart';

class LicenseLockScreen extends ConsumerStatefulWidget {
  const LicenseLockScreen({
    super.key,
    required this.info,
    this.showSignOut = true,
  });

  final LicenseInfo info;
  final bool showSignOut;

  @override
  ConsumerState<LicenseLockScreen> createState() => _LicenseLockScreenState();
}

class _LicenseLockScreenState extends ConsumerState<LicenseLockScreen> {
  final _keyCtrl = TextEditingController();
  bool _isActivating = false;
  String? _errorMessage;

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => _errorMessage = 'Please paste your signed activation key token.');
      return;
    }

    setState(() {
      _isActivating = true;
      _errorMessage = null;
    });

    final ok = await ref.read(licenseControllerProvider.notifier).activate(key);
    if (!mounted) return;

    if (!ok) {
      final state = ref.read(licenseControllerProvider);
      setState(() {
        _isActivating = false;
        _errorMessage = state.whenOrNull(error: (e, _) => e.toString()) ??
            'Invalid activation key for this Device ID.';
      });
    } else {
      setState(() => _isActivating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('License activated! All ClassKhata features are now unlocked.'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  void _copyDeviceId() {
    Clipboard.setData(ClipboardData(text: widget.info.machineId));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Device ID copied: ${widget.info.machineId}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headingColor = AppColors.headingCol(context);
    final borderColor = AppColors.borderCol(context);
    final mutedColor = isDark ? AppColors.darkTextSecondary : AppColors.textMuted;
    final currentUser = ref.watch(authSessionNotifierProvider);

    final (title, subtitle, icon, accentColor) = switch (widget.info.status) {
      LicenseStatus.clockRollbackDetected => (
          'Clock Rollback Detected — App Locked',
          'System clock tampering was detected. All features are closed until you restore the clock or activate a lifetime license.',
          Icons.access_time_filled,
          Colors.orange.shade800,
        ),
      LicenseStatus.tampered => (
          'License Integrity Alert — App Locked',
          'Stored license or trial data could not be verified. All features are closed until a valid activation key is entered.',
          Icons.security_update_warning,
          Colors.red.shade700,
        ),
      _ => (
          '7-Day Free Trial Ended — Activation Required',
          'Your 7-day free trial period has finished. All school features are closed until you activate this device.',
          Icons.lock_outline,
          Colors.red.shade700,
        ),
    };

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: borderColor),
              ),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 38, color: accentColor),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: headingColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: mutedColor, height: 1.4),
                    ),
                    const SizedBox(height: 22),

                    // Device ID Display & Copy
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.subCardBg(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.computer, size: 20, color: headingColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Your Device ID (Send to Vendor for Activation Key)',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: mutedColor),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  widget.info.machineId,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    letterSpacing: 1.4,
                                    color: headingColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.copy, size: 15),
                                label: const Text('Copy Device ID'),
                                onPressed: _copyDeviceId,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Copy the Device ID above and request your signed activation key. Your saved students, fees, payroll, and store data remain safely intact.',
                      style: TextStyle(fontSize: 12, color: mutedColor, height: 1.35),
                    ),
                    const SizedBox(height: 18),

                    AppTextField(
                      controller: _keyCtrl,
                      label: 'Activation Key Token *',
                      hint: 'Paste your signed ClassKhata activation key here...',
                      maxLines: 4,
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.red, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),
                    PrimaryButton(
                      label: _isActivating ? 'Verifying Key...' : 'Activate License',
                      icon: Icons.vpn_key_rounded,
                      isLoading: _isActivating,
                      onPressed: _isActivating ? null : _activate,
                    ),

                    if (widget.showSignOut && currentUser != null) ...[
                      const SizedBox(height: 12),
                      TextButton.icon(
                        icon: const Icon(Icons.logout, size: 16),
                        label: const Text('Sign Out to Login Screen'),
                        onPressed: () {
                          ref.read(authSessionNotifierProvider.notifier).logout();
                          GoRouter.maybeOf(context)?.go('/login');
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
