import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:jolaju_gestao_and/core/api/api_error.dart';
import 'package:jolaju_gestao_and/core/auth/auth_service.dart';
import 'package:jolaju_gestao_and/core/auth/password_hasher.dart';
import 'package:jolaju_gestao_and/core/auth/session_controller.dart';
import 'package:jolaju_gestao_and/core/auth/user_profile.dart';

class _MemorySessionStore implements SessionStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<List<String>> keys() async => values.keys.toList();
}

class _RejectingAuthService extends AuthService {
  _RejectingAuthService() : super(baseUrl: 'http://127.0.0.1:1');

  @override
  Future<AuthSessionData> login({
    required String username,
    required String password,
    required String deviceId,
  }) async {
    throw const ApiException(
      message: 'Credenciais inválidas.',
      statusCode: 401,
      code: 'INVALID_CREDENTIALS',
    );
  }
}

void main() {
  test(
    'reautenticação silenciosa recusada mantém a sessão offline e as credenciais',
    () async {
      final store = _MemorySessionStore();
      final hasher = PasswordHasher(iterations: 1000);
      final verifier = await hasher.hash('senha-offline');
      const user = UserProfile(
        id: 'gestor-1',
        username: 'gestor',
        fullName: 'Gestor Jolaju',
        roles: {'ADMIN'},
      );

      await store.write(
        'jolaju_offline_verifier_v1:gestor',
        jsonEncode({
          'username': 'gestor',
          'user': user.toJson(),
          'salt': verifier.salt,
          'hash': verifier.hash,
          'iterations': verifier.iterations,
        }),
      );

      final session = SessionController(
        authService: _RejectingAuthService(),
        store: store,
        deviceId: 'offline-reconnect-test-device',
      );
      addTearDown(session.dispose);
      await session.initialize();

      await session.login(username: 'gestor', password: 'senha-offline');
      // O login offline agenda a reautenticação em microtask.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(session.isLoggedIn, isTrue);
      expect(session.user?.id, 'gestor-1');
      expect(store.values.containsKey('jolaju_credentials_v1'), isTrue);
      expect(
        store.values.keys.any(
          (key) => key.startsWith('jolaju_offline_verifier_v1:'),
        ),
        isTrue,
      );
      expect(session.errorMessage, contains('O trabalho continua'));
    },
  );
}
