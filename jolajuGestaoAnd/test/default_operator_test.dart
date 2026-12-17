import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_and/app/app_services.dart';
import 'package:jolaju_gestao_and/core/api/api_client.dart';
import 'package:jolaju_gestao_and/core/auth/auth_service.dart';
import 'package:jolaju_gestao_and/core/auth/password_hasher.dart';
import 'package:jolaju_gestao_and/core/auth/session_controller.dart';
import 'package:jolaju_gestao_and/data/local/app_database.dart';
import 'package:jolaju_gestao_and/data/local/local_store.dart';
import 'package:jolaju_gestao_and/data/remote/gestao_api.dart';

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

class _OfflineAuthService extends AuthService {
  _OfflineAuthService() : super(baseUrl: 'http://127.0.0.1:1');
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test('operador padrão fica pronto a entrar sem internet', () async {
    final store = _MemorySessionStore();
    final session = SessionController(
      authService: _OfflineAuthService(),
      store: store,
      passwordHasher: PasswordHasher(iterations: 1000),
      deviceId: 'default-operator-test-device',
    );
    addTearDown(session.dispose);
    await session.initialize();

    final database = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      path: ':memory:',
    );
    addTearDown(database.close);
    final api = GestaoApi(
      ApiClient(
        baseUrl: 'http://127.0.0.1:1',
        tokenSource: session,
        deviceId: 'default-operator-test-device',
      ),
      LocalStore(database),
    );

    await AppServices.ensureDefaultOperator(session: session, api: api);

    final verifier = store.values['jolaju_offline_verifier_v1:lando'];
    expect(verifier, isNotNull);
    final saved = jsonDecode(verifier!) as Map<String, dynamic>;
    expect(saved['user']['roles'], contains('OPERATOR'));

    // A conta entra offline: nenhuma chamada ao servidor é necessária.
    await session.login(username: 'lando', password: 'lando123');
    expect(session.isLoggedIn, isTrue);
    expect(session.user?.isOperator, isTrue);
    expect(session.accessToken, isNull);

    // O utilizador continua a poder entrar com a senha guardada.
    await session.logout();
    await session.login(username: 'lando', password: 'lando123');
    expect(session.user?.username, 'lando');
  });

  test('bootstrap não repõe nem duplica um operador já existente', () async {
    final store = _MemorySessionStore();
    final session = SessionController(
      authService: _OfflineAuthService(),
      store: store,
      passwordHasher: PasswordHasher(iterations: 1000),
      deviceId: 'existing-operator-test-device',
    );
    addTearDown(session.dispose);
    await session.initialize();

    final hasher = PasswordHasher(iterations: 1000);
    final v = await hasher.hash('senha-da-gestao');
    await store.write(
      'jolaju_offline_verifier_v1:lando',
      jsonEncode({
        'username': 'operador',
        'user': {
          'id': 'operador-gestao',
          'username': 'operador',
          'fullName': 'Operador da Gestão',
          'roles': ['OPERATOR'],
        },
        'salt': v.salt,
        'hash': v.hash,
        'iterations': v.iterations,
      }),
    );

    final database = AppDatabase(
      factory: databaseFactoryFfiNoIsolate,
      path: ':memory:',
    );
    addTearDown(database.close);
    final api = GestaoApi(
      ApiClient(
        baseUrl: 'http://127.0.0.1:1',
        tokenSource: session,
        deviceId: 'existing-operator-test-device',
      ),
      LocalStore(database),
    );

    await AppServices.ensureDefaultOperator(session: session, api: api);

    expect((await api.localCouriers()), isEmpty);
    await session.login(username: 'operador', password: 'senha-da-gestao');
    expect(session.user?.fullName, 'Operador da Gestão');
  });
}
