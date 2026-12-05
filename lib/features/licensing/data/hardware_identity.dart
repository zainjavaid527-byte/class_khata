/// Generates a stable hardware identifier (Device ID / Machine ID) for offline licensing.
library;

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

class HardwareIdentity {
  HardwareIdentity._();

  /// Returns a stable, hashed Device ID for this computer in the format `CK-XXXX-XXXX-XXXX`.
  /// An optional [mockSeed] can be provided for deterministic unit testing.
  static String getMachineId({String? mockSeed}) {
    if (mockSeed != null) {
      final digest = sha256.convert(utf8.encode(mockSeed)).toString().toUpperCase();
      return 'CK-${digest.substring(0, 4)}-${digest.substring(4, 8)}-${digest.substring(8, 12)}';
    }

    final buffer = StringBuffer();

    if (Platform.isMacOS) {
      final uuid = _readMacHardwareUuid();
      if (uuid != null && uuid.isNotEmpty) {
        buffer.write('MAC|$uuid');
      } else {
        buffer.write(
          'MAC|${Platform.localHostname}|${Platform.operatingSystem}|${Platform.numberOfProcessors}',
        );
      }
    } else if (Platform.isLinux) {
      final linuxId = _readLinuxMachineId();
      if (linuxId != null && linuxId.isNotEmpty) {
        buffer.write('LINUX|$linuxId');
      } else {
        buffer.write(
          'LINUX|${Platform.localHostname}|${Platform.operatingSystem}|${Platform.numberOfProcessors}',
        );
      }
    } else {
      // Windows hardware/environment fingerprint
      buffer.write(Platform.environment['COMPUTERNAME'] ?? Platform.localHostname);
      buffer.write('|');
      buffer.write(Platform.environment['PROCESSOR_IDENTIFIER'] ?? 'GENERIC-CPU');
      buffer.write('|');
      buffer.write(Platform.environment['PROCESSOR_ARCHITECTURE'] ?? 'AMD64');
      buffer.write('|');
      buffer.write(Platform.environment['NUMBER_OF_PROCESSORS'] ?? '${Platform.numberOfProcessors}');
      buffer.write('|');
      buffer.write(Platform.environment['SystemDrive'] ?? 'C:');
    }

    final raw = buffer.toString();
    final digest = sha256.convert(utf8.encode(raw)).toString().toUpperCase();

    // Format as CK-XXXX-XXXX-XXXX
    return 'CK-${digest.substring(0, 4)}-${digest.substring(4, 8)}-${digest.substring(8, 12)}';
  }

  static String? _readMacHardwareUuid() {
    try {
      final res = Process.runSync('ioreg', ['-rd1', '-c', 'IOPlatformExpertDevice']);
      if (res.exitCode != 0) return null;
      final out = res.stdout?.toString() ?? '';
      final match = RegExp(r'"IOPlatformUUID"\s*=\s*"([^"]+)"').firstMatch(out);
      return match?.group(1)?.trim();
    } catch (_) {
      return null;
    }
  }

  static String? _readLinuxMachineId() {
    try {
      for (final path in const ['/etc/machine-id', '/var/lib/dbus/machine-id']) {
        final f = File(path);
        if (f.existsSync()) {
          final id = f.readAsStringSync().trim();
          if (id.isNotEmpty) return id;
        }
      }
    } catch (_) {}
    return null;
  }
}
