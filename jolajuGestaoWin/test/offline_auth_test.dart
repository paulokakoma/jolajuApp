import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/core/api/api_client.dart';
import 'package:jolaju_gestao_win/core/auth/auth_controller.dart';
import 'package:jolaju_gestao_win/core/auth/session_store.dart';
import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/auth_session.dart';
import 'package:jolaju_gestao_win/data/models/client.dart';
import 'package:jolaju_gestao_win/data/outbox/outbox_service.dart';
import 'package:jolaju_gestao_win/data/repositories/client_repository.dart';
import 'package:jolaju_gestao_win/data/repositories/user_repository.dart';

class _MemorySessionStore extends SessionStore {
  AuthSession? session;

  @override
  Future<AuthSession?> read() async => session;

  @override
  Future<void> write(AuthSession session) async {
    this.session = session;
  }

  @override
  Future<void> clear() async {
    session = null;
  }

  @override
  Future<String> ensureDeviceId() async => 'offline-auth-test-device';
}

const _user = UserSummary(
  id: 'offline-user',
  username: 'admin',
  fullName: 'Administrador',
  roles: {'ADMIN'},
);

UserRepository _userRepository(AppDatabase database) {
  return UserRepository(
    database: database,
    passwordHasher: OfflinePasswordHasher(iterations: 1000),
  );
}

AuthController _authController({
  required ApiClient api,
  required _MemorySessionStore store,
  required UserRepository users,
}) {
  return AuthController(
    api: api,
    store: store,
    outboxActor: OutboxActor(),
    userRepository: users,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test(
    'SQLite verifies salted credentials and keeps them after logout',
    () async {
      final database = await AppDatabase.openInMemory();
      final users = _userRepository(database);
      final store = _MemorySessionStore();
      final api = ApiClient(
        baseUrl: 'http://127.0.0.1:1',
        deviceId: 'offline-auth-test-device',
      );
      final auth = _authController(api: api, store: store, users: users);
      addTearDown(() async {
        auth.dispose();
        await database.close();
      });

      await users.cacheAuthenticatedUser(_user, password: 'correct horse');
      final cached = (await database.db.query('users')).single;
      expect(cached['offline_salt'], isNotEmpty);
      expect(cached['offline_hash'], isNotEmpty);
      expect(cached.values, isNot(contains('correct horse')));
      expect(cached.containsKey('password'), isFalse);
      expect(cached.containsKey('password_hash'), isFalse);

      await auth.initialize();
      expect(
        await auth.login(username: 'admin', password: 'incorrect'),
        isFalse,
      );
      expect(auth.session, isNull);

      expect(
        await auth.login(username: 'admin', password: 'correct horse'),
        isTrue,
      );
      expect(auth.session?.offline, isTrue);
      expect(api.accessToken, isEmpty);
      expect(auth.notice, contains('Sem ligação ao servidor'));

      final restoredApi = ApiClient(
        baseUrl: 'http://127.0.0.1:1',
        deviceId: 'offline-auth-test-device',
      );
      final restoredAuth = _authController(
        api: restoredApi,
        store: store,
        users: users,
      );
      addTearDown(restoredAuth.dispose);
      await restoredAuth.initialize();
      expect(restoredAuth.session, isNull);
      expect(restoredApi.accessToken, isEmpty);

      await restoredAuth.logout();
      expect(restoredAuth.session, isNull);
      expect(
        await users.authenticateOffline(
          username: 'admin',
          password: 'correct horse',
        ),
        isNotNull,
      );
      expect(
        await users.authenticateOffline(username: 'admin', password: 'wrong'),
        isNull,
      );
    },
  );

  test('server rejection still allows local client registration', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final serverSubscription = server.listen((request) async {
      request.response
        ..statusCode = HttpStatus.unauthorized
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'status': HttpStatus.unauthorized,
            'code': 'INVALID_CREDENTIALS',
            'message': 'Credenciais inválidas.',
          }),
        );
      await request.response.close();
    });
    final database = await AppDatabase.openInMemory();
    final users = _userRepository(database);
    await users.cacheAuthenticatedUser(_user, password: 'correct horse');
    final store = _MemorySessionStore();
    final outbox = OutboxService(database: database, actor: OutboxActor());
    final api = ApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
      deviceId: 'offline-auth-test-device',
    );
    final auth = _authController(api: api, store: store, users: users);
    final clients = ClientRepository(database: database, outbox: outbox);
    addTearDown(() async {
      auth.dispose();
      await database.close();
      await serverSubscription.cancel();
      await server.close(force: true);
    });

    await auth.initialize();
    expect(
      await auth.login(username: 'admin', password: 'correct horse'),
      isTrue,
    );
    expect(auth.session?.offline, isTrue);
    expect(auth.notice, contains('O servidor recusou'));

    final client = await clients.createLocal(
      name: 'Cliente Local',
      phoneRaw: '923456789',
      block: '5',
      residenceType: ResidenceType.casa,
      building: '12',
      locationReference: 'Portão azul',
      consentOperational: true,
    );

    expect(await clients.findById(client.id), isNotNull);
    expect(await outbox.pendingCount(), 1);
  });

  test('upgrades a version 2 user table without losing profiles', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'jolaju-offline-auth-',
    );
    final databasePath = p.join(temporaryDirectory.path, 'version-2.db');
    final version2 = await databaseFactory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE users (
              id TEXT PRIMARY KEY NOT NULL,
              username TEXT NOT NULL UNIQUE,
              email TEXT,
              full_name TEXT NOT NULL,
              roles_json TEXT NOT NULL,
              cached_at TEXT NOT NULL
            )
          ''');
          await database.insert('users', {
            'id': 'existing-user',
            'username': 'admin',
            'email': null,
            'full_name': 'Administrador',
            'roles_json': '["ADMIN"]',
            'cached_at': '2025-01-01T00:00:00Z',
          });
        },
      ),
    );
    await version2.close();

    final database = await AppDatabase.open(databasePath: databasePath);
    addTearDown(() async {
      await database.close();
      await temporaryDirectory.delete(recursive: true);
    });
    final cached = (await database.db.query('users')).single;

    expect(cached['id'], 'existing-user');
    expect(cached['username'], 'admin');
    expect(cached['offline_enabled'], 0);
    expect(cached['offline_salt'], isNull);
    expect(cached['offline_hash'], isNull);
  });
}
