import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/app_database.dart';
import '../models/auth_session.dart';
import '../models/managed_user.dart';

/// Perfil local e verificador de palavra-passe para autenticação offline.
class UserRepository {
  UserRepository({
    required this.database,
    OfflinePasswordHasher? passwordHasher,
  }) : _passwordHasher = passwordHasher ?? OfflinePasswordHasher();

  final AppDatabase database;
  final OfflinePasswordHasher _passwordHasher;

  Future<void> cacheAuthenticatedUser(
    UserSummary user, {
    String? password,
  }) async {
    final username = user.username.trim();
    final fullName = user.fullName.trim();
    if (user.id.trim().isEmpty || username.isEmpty || fullName.isEmpty) {
      throw ArgumentError('O perfil devolvido pela API está incompleto.');
    }
    if (password != null && password.isEmpty) {
      throw ArgumentError('A palavra-passe não pode estar vazia.');
    }

    final roles = user.roles.toList()..sort();
    final credential = password == null
        ? null
        : await _passwordHasher._hash(password);
    final values = <String, Object?>{
      'id': user.id,
      'username': username,
      'email': user.email,
      'full_name': fullName,
      'roles_json': jsonEncode(roles),
      'cached_at': DateTime.now().toUtc().toIso8601String(),
    };

    await database.db.transaction((transaction) async {
      final existing = await transaction.query(
        'users',
        where: 'id = ?',
        whereArgs: [user.id],
        limit: 1,
      );
      if (credential != null) {
        values.addAll({
          'offline_salt': credential.salt,
          'offline_hash': credential.hash,
          'offline_iterations': credential.iterations,
          'offline_enabled': 1,
        });
      } else if (existing.isNotEmpty) {
        for (final column in const [
          'offline_salt',
          'offline_hash',
          'offline_iterations',
          'offline_enabled',
        ]) {
          values[column] = existing.single[column];
        }
      }

      if (existing.isEmpty) {
        await transaction.insert(
          'users',
          values,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      } else {
        await transaction.update(
          'users',
          values,
          where: 'id = ?',
          whereArgs: [user.id],
        );
      }
    });
  }

  /// Guarda a lista de utilizadores vinda da API (nomes e perfis), sem tocar
  /// nas credenciais offline de quem já iniciou sessão neste computador.
  Future<void> upsertManaged(List<ManagedUser> users) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await database.db.transaction((txn) async {
      for (final user in users) {
        if (user.id.isEmpty || user.username.isEmpty) continue;
        final values = <String, Object?>{
          'username': user.username,
          'email': user.email,
          'full_name': user.fullName.isEmpty ? user.username : user.fullName,
          'roles_json': jsonEncode(user.roles.toList()..sort()),
          'status': user.active ? 'ACTIVE' : 'DISABLED',
          'cached_at': now,
        };
        final updated = await txn.update(
          'users',
          values,
          where: 'id = ?',
          whereArgs: [user.id],
        );
        if (updated == 0) {
          // Um nome de acesso só pode existir uma vez: substitui registos antigos.
          await txn.delete('users', where: 'username = ?', whereArgs: [user.username]);
          await txn.insert('users', {'id': user.id, ...values});
        }
      }
    });
  }

  /// Entregadores ativos conhecidos neste computador, por nome.
  Future<List<ManagedUser>> couriers() async {
    final rows = await database.db.query(
      'users',
      where: "status = 'ACTIVE'",
      orderBy: 'full_name COLLATE NOCASE ASC',
    );
    return [
      for (final row in rows)
        if (_roles(row).contains('COURIER'))
          ManagedUser(
            id: row['id'] as String,
            username: row['username'] as String,
            fullName: row['full_name'] as String,
            email: row['email'] as String?,
            roles: _roles(row),
            active: true,
          ),
    ];
  }

  static Set<String> _roles(Map<String, Object?> row) {
    try {
      final decoded = jsonDecode(row['roles_json'] as String? ?? '[]');
      return {if (decoded is List) for (final r in decoded) r.toString()};
    } catch (_) {
      return const {};
    }
  }

  Future<UserSummary?> authenticateOffline({
    required String username,
    required String password,
  }) async {
    final rows = await database.db.query(
      'users',
      where: 'username = ? AND offline_enabled = 1',
      whereArgs: [username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.single;
    final salt = row['offline_salt'] as String?;
    final expectedHash = row['offline_hash'] as String?;
    final iterations = row['offline_iterations'] as int?;
    if (salt == null || expectedHash == null || iterations == null) {
      return null;
    }
    final matches = await _passwordHasher._verify(
      password: password,
      salt: salt,
      expectedHash: expectedHash,
      iterations: iterations,
    );
    if (!matches) return null;

    final decodedRoles = jsonDecode(row['roles_json'] as String);
    if (decodedRoles is! List) {
      throw const FormatException('A lista de permissões local é inválida.');
    }
    return UserSummary(
      id: row['id'] as String,
      username: row['username'] as String,
      fullName: row['full_name'] as String,
      email: row['email'] as String?,
      roles: decodedRoles.map((role) => role.toString()).toSet(),
    );
  }

  Future<void> clearOfflineCredentials(String userId) async {
    await database.db.update(
      'users',
      {
        'offline_salt': null,
        'offline_hash': null,
        'offline_iterations': null,
        'offline_enabled': 0,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }
}

class OfflinePasswordHasher {
  OfflinePasswordHasher({
    this.iterations = defaultIterations,
    Random? random,
  }) : _random = random ?? Random.secure();

  static const int defaultIterations = 600000;
  static const int maxAcceptedIterations = 1000000;
  static const int _saltLength = 16;
  static const int _hashBits = 256;

  final int iterations;
  final Random _random;

  Future<_OfflineCredential> _hash(String password) async {
    final salt = List<int>.generate(_saltLength, (_) => _random.nextInt(256));
    final derived = await _derive(password, salt, iterations);
    return _OfflineCredential(
      salt: base64Encode(salt),
      hash: base64Encode(derived),
      iterations: iterations,
    );
  }

  Future<bool> _verify({
    required String password,
    required String salt,
    required String expectedHash,
    required int iterations,
  }) async {
    if (iterations <= 0 || iterations > maxAcceptedIterations) return false;
    final saltBytes = base64Decode(salt);
    final expectedBytes = base64Decode(expectedHash);
    final actualBytes = await _derive(password, saltBytes, iterations);
    if (actualBytes.length != expectedBytes.length) return false;

    var difference = 0;
    for (var index = 0; index < actualBytes.length; index++) {
      difference |= actualBytes[index] ^ expectedBytes[index];
    }
    return difference == 0;
  }

  Future<List<int>> _derive(String password, List<int> salt, int rounds) async {
    final key = await Pbkdf2.hmacSha256(
      iterations: rounds,
      bits: _hashBits,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    return key.extractBytes();
  }
}

class _OfflineCredential {
  const _OfflineCredential({
    required this.salt,
    required this.hash,
    required this.iterations,
  });

  final String salt;
  final String hash;
  final int iterations;
}
