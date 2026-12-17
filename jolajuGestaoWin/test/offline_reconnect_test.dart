import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/core/api/api_client.dart';
import 'package:jolaju_gestao_win/core/auth/auth_controller.dart';
import 'package:jolaju_gestao_win/core/auth/session_store.dart';
import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/auth_session.dart';
import 'package:jolaju_gestao_win/data/outbox/outbox_service.dart';
import 'package:jolaju_gestao_win/data/repositories/user_repository.dart';

class _MemorySessionStore extends SessionStore {
  AuthSession? session;
  ({String username, String password})? credentials;

  @override
  Future<AuthSession?> read() async => session;

  @override
  Future<void> write(AuthSession value) async => session = value;

  @override
  Future<void> clear() async => session = null;

  @override
  Future<({String username, String password})?> readCredentials() async =>
      credentials;

  @override
  Future<void> writeCredentials(String username, String password) async {
    credentials = (username: username, password: password);
  }

  @override
  Future<void> clearCredentials() async => credentials = null;

  @override
  Future<String> ensureDeviceId() async => 'offline-reconnect-test-device';
}

const _user = UserSummary(
  id: 'offline-user',
  username: 'admin',
  fullName: 'Administrador',
  roles: {'ADMIN'},
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test(
    'reautenticação recusada em segundo plano mantém sessão e credenciais locais',
    () async {
      var status = HttpStatus.serviceUnavailable;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final subscription = server.listen((request) async {
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'status': status,
              'code': status == 401 ? 'INVALID_CREDENTIALS' : 'UNAVAILABLE',
              'message': status == 401
                  ? 'Credenciais inválidas.'
                  : 'Servidor indisponível.',
            }),
          );
        await request.response.close();
      });

      final database = await AppDatabase.openInMemory();
      final users = UserRepository(
        database: database,
        passwordHasher: OfflinePasswordHasher(iterations: 1000),
      );
      await users.cacheAuthenticatedUser(_user, password: 'senha-offline');
      final store = _MemorySessionStore();
      final api = ApiClient(
        baseUrl: 'http://${server.address.address}:${server.port}',
        deviceId: 'offline-reconnect-test-device',
      );
      final auth = AuthController(
        api: api,
        store: store,
        outboxActor: OutboxActor(),
        userRepository: users,
      );
      addTearDown(() async {
        auth.dispose();
        await database.close();
        await subscription.cancel();
        await server.close(force: true);
      });

      await auth.initialize();
      // Servidor em baixo: entra com o verificador guardado neste computador.
      expect(
        await auth.login(username: 'admin', password: 'senha-offline'),
        isTrue,
      );
      expect(auth.session?.offline, isTrue);
      final sessionBefore = auth.session;
      final credentialsBefore = store.credentials;

      // O timer de sincronização tenta entrar no servidor; a senha foi
      // alterada noutro aparelho e o servidor recusa (401).
      status = HttpStatus.unauthorized;
      expect(await auth.tryGoOnline(), isFalse);

      expect(auth.session, same(sessionBefore));
      expect(store.credentials, credentialsBefore);
      expect(auth.isAuthenticated, isTrue);
      expect(auth.notice, contains('O trabalho continua'));
    },
  );
}
