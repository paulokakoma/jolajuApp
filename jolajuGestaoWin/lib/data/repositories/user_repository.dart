import 'dart:convert';
import 'dart:isolate';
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
        // O mesmo nome com outro id (ex.: o administrador criado localmente
        // antes do primeiro login online) passa a ter o id do servidor.
        final sameName = await transaction.query(
          'users',
          where: 'username = ? COLLATE NOCASE',
          whereArgs: [username],
          limit: 1,
        );
        if (credential == null && sameName.isNotEmpty) {
          for (final column in _offlineColumns) {
            values[column] = sameName.single[column];
          }
        }
        await transaction.delete(
          'users',
          where: 'username = ? COLLATE NOCASE',
          whereArgs: [username],
        );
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
          // Um nome de acesso só pode existir uma vez: substitui registos
          // antigos, mas mantém o verificador offline para continuar a
          // entrar sem ligação.
          final previous = await txn.query(
            'users',
            where: 'username = ? COLLATE NOCASE',
            whereArgs: [user.username],
            limit: 1,
          );
          await txn.delete(
            'users',
            where: 'username = ? COLLATE NOCASE',
            whereArgs: [user.username],
          );
          await txn.insert('users', {
            'id': user.id,
            ...values,
            if (previous.isNotEmpty)
              for (final column in _offlineColumns)
                column: previous.single[column],
          });
        }
      }
    });
  }

  /// Entregadores ativos conhecidos neste computador, por nome.
  /// Contas geridas pelo gestor (entregadores e operadores), ativas ou não.
  Future<List<ManagedUser>> staff() async {
    final rows = await database.db.query(
      'users',
      orderBy: 'full_name COLLATE NOCASE ASC',
    );
    return [
      for (final row in rows)
        if (_roles(row).contains('COURIER') || _roles(row).contains('OPERATOR'))
          ManagedUser(
            id: row['id'] as String,
            username: row['username'] as String,
            fullName: row['full_name'] as String,
            email: row['email'] as String?,
            roles: _roles(row),
            active: (row['status'] as String? ?? 'ACTIVE') == 'ACTIVE',
          ),
    ];
  }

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
      return {
        if (decoded is List)
          for (final r in decoded) r.toString(),
      };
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
      where:
          "username = ? COLLATE NOCASE AND offline_enabled = 1 "
          "AND COALESCE(status, 'ACTIVE') = 'ACTIVE'",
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

  /// A conta foi criada (ou mudou de palavra-passe) neste computador e isso
  /// ainda não chegou ao servidor: o login vale com a base local.
  Future<bool> hasPendingAccountChange(String username) async {
    final rows = await database.db.rawQuery(
      '''
      SELECT 1 FROM outbox o JOIN users u ON u.id = o.aggregate_id
      WHERE u.username = ? COLLATE NOCASE
        AND o.event_type IN ('COURIER_CREATED', 'COURIER_PASSWORD_RESET')
        AND o.status IN ('PENDENTE', 'ENVIADO')
      LIMIT 1
      ''',
      [username.trim()],
    );
    return rows.isNotEmpty;
  }

  /// Guarda o verificador offline de uma conta criada aqui pelo gestor
  /// (ex.: operador): entra neste computador mesmo sem ligação.
  Future<void> rememberOfflinePassword(String userId, String password) async {
    final credential = await _passwordHasher._hash(password);
    await database.db.update(
      'users',
      {
        'offline_salt': credential.salt,
        'offline_hash': credential.hash,
        'offline_iterations': credential.iterations,
        'offline_enabled': 1,
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  static const List<String> _offlineColumns = [
    'offline_salt',
    'offline_hash',
    'offline_iterations',
    'offline_enabled',
  ];

  /// Garante o utilizador inicial na base local, com a mesma palavra-passe
  /// do administrador criado pelo servidor no primeiro arranque. Assim é
  /// possível entrar sem ligação mesmo antes do primeiro login online.
  /// Não mexe num utilizador que já tenha credencial offline.
  Future<void> ensureBootstrapUser({
    required String username,
    required String password,
    required String fullName,
  }) async {
    final name = username.trim();
    if (name.isEmpty || password.isEmpty) return;
    final existing = await database.db.query(
      'users',
      where: 'username = ? COLLATE NOCASE',
      whereArgs: [name],
      limit: 1,
    );
    if (existing.isNotEmpty && existing.single['offline_hash'] != null) {
      return;
    }
    final credential = await _passwordHasher._hash(password);
    final offline = {
      'offline_salt': credential.salt,
      'offline_hash': credential.hash,
      'offline_iterations': credential.iterations,
      'offline_enabled': 1,
    };
    if (existing.isNotEmpty) {
      await database.db.update(
        'users',
        offline,
        where: 'id = ?',
        whereArgs: [existing.single['id']],
      );
      return;
    }
    await database.db.insert('users', {
      'id': 'local-$name',
      'username': name,
      'full_name': fullName,
      'roles_json': jsonEncode(['ADMIN']),
      'cached_at': DateTime.now().toUtc().toIso8601String(),
      'status': 'ACTIVE',
      ...offline,
    });
  }

  /// Se [username] já iniciou sessão online neste computador (e por isso
  /// pode entrar sem ligação).
  Future<bool> hasOfflineCredential(String username) async {
    final rows = await database.db.query(
      'users',
      columns: ['id'],
      where:
          'username = ? COLLATE NOCASE AND offline_enabled = 1 '
          'AND offline_hash IS NOT NULL',
      whereArgs: [username.trim()],
      limit: 1,
    );
    return rows.isNotEmpty;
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
  OfflinePasswordHasher({this.iterations = defaultIterations, Random? random})
    : _random = random ?? Random.secure();

  /// Iterações para verificadores novos. Os já guardados mantêm as suas
  /// (cada linha guarda o número com que foi calculada).
  static const int defaultIterations = 120000;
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

  /// Calculado num isolate: o PBKDF2 em Dart puro demora e não pode
  /// congelar a interface.
  Future<List<int>> _derive(String password, List<int> salt, int rounds) {
    final passwordBytes = utf8.encode(password);
    final nonce = List<int>.of(salt);
    return Isolate.run(() async {
      final key = await Pbkdf2.hmacSha256(
        iterations: rounds,
        bits: _hashBits,
      ).deriveKey(secretKey: SecretKey(passwordBytes), nonce: nonce);
      return key.extractBytes();
    });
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
