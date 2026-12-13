import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

/// Verificador PBKDF2 da senha, para o login sem internet. A senha nunca é
/// guardada; o cálculo corre num isolate para não congelar o ecrã.
class PasswordHasher {
  PasswordHasher({this.iterations = 120000, Random? random})
    : _random = random ?? Random.secure();

  final int iterations;
  final Random _random;

  Future<({String salt, String hash, int iterations})> hash(
    String password,
  ) async {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final derived = await _derive(password, salt, iterations);
    return (
      salt: base64Encode(salt),
      hash: base64Encode(derived),
      iterations: iterations,
    );
  }

  Future<bool> verify({
    required String password,
    required String salt,
    required String hash,
    required int iterations,
  }) async {
    if (iterations <= 0 || iterations > 1000000) return false;
    final expected = base64Decode(hash);
    final actual = await _derive(password, base64Decode(salt), iterations);
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  static Future<List<int>> _derive(
    String password,
    List<int> salt,
    int rounds,
  ) {
    final secret = utf8.encode(password);
    final nonce = List<int>.of(salt);
    return Isolate.run(() async {
      final key = await Pbkdf2.hmacSha256(
        iterations: rounds,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(secret), nonce: nonce);
      return key.extractBytes();
    });
  }
}
