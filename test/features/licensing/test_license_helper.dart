import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Generates an ephemeral RSA-2048 keypair strictly for automated tests so CI
/// never depends on the local production key-generation script.
({RSAPublicKey publicKey, RSAPrivateKey privateKey}) generateTestRsaKeyPair() {
  final secureRandom = FortunaRandom();
  final seedSource = Random.secure();
  final seeds = List<int>.generate(32, (_) => seedSource.nextInt(256));
  secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));

  final keyGen = RSAKeyGenerator()
    ..init(
      ParametersWithRandom(
        RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
        secureRandom,
      ),
    );
  final pair = keyGen.generateKeyPair();
  return (
    publicKey: pair.publicKey as RSAPublicKey,
    privateKey: pair.privateKey as RSAPrivateKey,
  );
}

String generateTestSignedLicenseKey({
  required RSAPrivateKey privateKey,
  required String machineId,
  required String academyName,
  String licenseType = 'lifetime',
}) {
  final payload = {
    'app': 'ClassKhata',
    'version': '1.0',
    'machineId': machineId,
    'academyName': academyName,
    'licenseType': licenseType,
    'issuedAt': DateTime.now().toUtc().toIso8601String(),
    'nonce': 'CK-TEST-${DateTime.now().millisecondsSinceEpoch}',
  };

  final payloadBytes = utf8.encode(jsonEncode(payload));
  final payloadB64 = base64Url.encode(payloadBytes);

  final signer = RSASigner(SHA256Digest(), '0609608648016503040201');
  signer.init(true, PrivateKeyParameter<RSAPrivateKey>(privateKey));
  final signature = signer.generateSignature(Uint8List.fromList(payloadBytes));
  final sigB64 = base64Url.encode(signature.bytes);

  return '$payloadB64.$sigB64';
}
