import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/app/app_dependencies.dart';
import 'package:jolaju_gestao_win/core/auth/session_store.dart';
import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/auth_session.dart';
import 'package:jolaju_gestao_win/data/models/client.dart';

class _MemorySessionStore extends SessionStore {
  @override
  Future<AuthSession?> read() async => null;

  @override
  Future<void> write(AuthSession session) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<String> ensureDeviceId() async => 'local-refresh-test-device';
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test(
    'escrita local avisa as abas sem sincronizar com o servidor',
    () async {
      final db = await AppDatabase.openInMemory();
      final deps = await AppDependencies.create(
        databaseOverride: db,
        sessionStoreOverride: _MemorySessionStore(),
        startSyncTimer: false,
      );
      addTearDown(() async {
        deps.dispose();
        await db.close();
      });

      final before = await deps.dashboard.load();
      var notices = 0;
      deps.localDataRevision.addListener(() => notices++);

      await deps.clients.createLocal(
        name: 'Cliente Sem Servidor',
        phoneRaw: '923111222',
        block: '5',
        residenceType: ResidenceType.casa,
        building: '12',
        locationReference: 'Portão azul',
        consentOperational: true,
        status: ClientStatus.ativo,
      );

      final after = await deps.dashboard.load();
      expect(after.activeClients, before.activeClients + 1);
      expect(notices, greaterThan(0));
      expect(deps.sync.lastSyncedAt, isNull);
    },
  );
}
