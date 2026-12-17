import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/app/app_dependencies.dart';
import 'package:jolaju_gestao_win/core/auth/session_store.dart';
import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/auth_session.dart';
import 'package:jolaju_gestao_win/data/repositories/user_repository.dart';
import 'package:jolaju_gestao_win/main.dart';

class _InMemorySessionStore extends SessionStore {
  _InMemorySessionStore({this.initial});

  AuthSession? initial;
  ({String username, String password})? credentials;

  @override
  Future<AuthSession?> read() async => initial;

  @override
  Future<void> write(AuthSession session) async {
    initial = session;
  }

  @override
  Future<void> clear() async {
    initial = null;
  }

  @override
  Future<String> ensureDeviceId() async => 'test-windows-device';

  @override
  Future<({String username, String password})?> readCredentials() async =>
      credentials;

  @override
  Future<void> writeCredentials(String username, String password) async {
    credentials = (username: username, password: password);
  }

  @override
  Future<void> clearCredentials() async {
    credentials = null;
  }
}

AuthSession _fakeSession() {
  return AuthSession(
    accessToken: 'test-access-token',
    refreshToken: 'test-refresh-token',
    obtainedAt: DateTime.now().toUtc(),
    user: const UserSummary(
      id: 'user-1',
      username: 'gestor',
      fullName: 'Maria Gestora',
      roles: {'MANAGER'},
    ),
  );
}

Future<void> _cacheOfflineManager(
  AppDependencies dependencies,
  WidgetTester tester,
) async {
  final users = UserRepository(
    database: dependencies.database,
    passwordHasher: OfflinePasswordHasher(iterations: 1000),
  );
  await tester.runAsync(
    () => users.cacheAuthenticatedUser(
      _fakeSession().user,
      password: 'correct horse',
    ),
  );
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    await initializeDateFormatting('pt_PT');
  });

  testWidgets('Mostra login quando a autenticação é obrigatória', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await AppDatabase.openInMemory();
    final deps = await AppDependencies.create(
      databaseOverride: db,
      sessionStoreOverride: _InMemorySessionStore(),
      startSyncTimer: false,
    );
    await _cacheOfflineManager(deps, tester);
    addTearDown(() async {
      deps.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      JolajuGestaoWinApp(dependencies: deps, requireLogin: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sessão'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.textContaining('endereço do servidor'), findsNothing);
    expect(find.byKey(const Key('login-server-url')), findsNothing);
    final loginButtonSize = tester.getSize(
      find.byKey(const Key('login-submit')),
    );
    expect(loginButtonSize.width, 180);
    expect(loginButtonSize.height, 40);
    expect(find.textContaining('Africa/Luanda'), findsNothing);
    expect(find.textContaining('Distribuição sob controlo'), findsNothing);
    expect(find.textContaining('Clientes, encomendas, entregas'), findsNothing);
  });

  testWidgets('Abre em modo local quando o login está desligado', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await AppDatabase.openInMemory();
    final deps = await AppDependencies.create(
      databaseOverride: db,
      sessionStoreOverride: _InMemorySessionStore(),
      startSyncTimer: false,
    );
    addTearDown(() async {
      deps.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      JolajuGestaoWinApp(dependencies: deps, requireLogin: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entregas de hoje'), findsAtLeastNWidgets(1));
    expect(find.text('Entrar'), findsNothing);
  });

  testWidgets('Navega entre módulos e cria cliente offline na UI Windows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await AppDatabase.openInMemory();
    final deps = await AppDependencies.create(
      databaseOverride: db,
      sessionStoreOverride: _InMemorySessionStore(),
      startSyncTimer: false,
    );
    await _cacheOfflineManager(deps, tester);
    final cachedUsers = await db.db.query('users');
    expect(cachedUsers, hasLength(1));
    expect(cachedUsers.single['username'], 'gestor');
    expect(cachedUsers.single['full_name'], 'Maria Gestora');
    expect(cachedUsers.single.containsKey('password_hash'), isFalse);
    addTearDown(() async {
      deps.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      JolajuGestaoWinApp(dependencies: deps, requireLogin: false),
    );
    await tester.pumpAndSettle();

    // Painel principal carregado
    expect(find.text('Entregas de hoje'), findsAtLeastNWidgets(1));
    expect(find.text('Visão geral'), findsOneWidget);

    // Navegar para Clientes
    await tester.tap(find.text('Clientes').first);
    await tester.pumpAndSettle();
    expect(find.text('Lista de clientes'), findsOneWidget);

    // Abrir diálogo Novo cliente e criar registo offline
    await tester.tap(find.widgetWithText(FilledButton, 'Novo cliente').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome completo *'),
      'António Sebastião',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Telemóvel (+244) *'),
      '923456789',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Quadra nº *'),
      '5',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Casa nº *'),
      '12',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Referência de localização *'),
      'Portão azul',
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Guardar cliente'));
    await tester.pumpAndSettle();

    expect(find.text('António Sebastião'), findsOneWidget);
    expect(find.text('+244923456789'), findsOneWidget);
    expect(await deps.outbox.pendingCount(), 1);

    // Navegar pelos restantes módulos sem erros
    for (final label in [
      'Encomendas',
      'Entregas',
      'Equipa',
      'Garrafões',
      'Financeiro',
      'Relatórios',
      'Mensagens SMS',
      'Configurações',
      'Sincronização',
    ]) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }

    expect(find.text('Estado do servidor'), findsOneWidget);
  });

  testWidgets('Exige novo login ao iniciar com uma sessão offline guardada', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await AppDatabase.openInMemory();
    final offlineSession = _fakeSession().copyWith(
      accessToken: '',
      refreshToken: '',
      offline: true,
    );
    final deps = await AppDependencies.create(
      databaseOverride: db,
      sessionStoreOverride: _InMemorySessionStore(initial: offlineSession),
      startSyncTimer: false,
    );
    await _cacheOfflineManager(deps, tester);
    addTearDown(() async {
      deps.dispose();
      await db.close();
    });

    await tester.pumpWidget(JolajuGestaoWinApp(dependencies: deps));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sessão'), findsOneWidget);
    expect(find.text('Sessão offline'), findsNothing);
  });
}
