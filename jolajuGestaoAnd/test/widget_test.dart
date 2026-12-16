import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:jolaju_gestao_and/core/auth/auth_service.dart';
import 'package:jolaju_gestao_and/core/auth/session_controller.dart';
import 'package:jolaju_gestao_and/main.dart';
import 'package:jolaju_gestao_and/ui/session_gate.dart';

class _MemoryWelcomeStateStore implements WelcomeStateStore {
  _MemoryWelcomeStateStore({this.completed = false});

  bool completed;

  @override
  Future<bool> hasCompletedWelcome() async => completed;

  @override
  Future<void> completeWelcome() async {
    completed = true;
  }
}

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

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_PT');
  });

  testWidgets(
    'first launch animates splash, shows welcome and continues to the session gate',
    (tester) async {
      final store = _MemoryWelcomeStateStore();
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        JolajuApp(
          welcomeStateStore: store,
          splashDuration: const Duration(milliseconds: 450),
        ),
      );

      expect(find.byKey(const Key('splash-screen')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('welcome-screen')), findsOneWidget);
      expect(find.text('Bem-vindo à Jolaju App'), findsOneWidget);

      await tester.tap(find.byKey(const Key('welcome-start')));
      await tester.pump();

      expect(store.completed, isTrue);
      expect(find.byKey(const Key('welcome-screen')), findsNothing);
      expect(find.byType(SessionGate), findsOneWidget);
    },
  );

  testWidgets('returning user skips the welcome and goes to the session gate', (
    tester,
  ) async {
    await tester.pumpWidget(
      JolajuApp(
        welcomeStateStore: _MemoryWelcomeStateStore(completed: true),
        splashDuration: const Duration(milliseconds: 250),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byKey(const Key('welcome-screen')), findsNothing);
    expect(find.byType(SessionGate), findsOneWidget);
  });

  testWidgets('login asks for both fields before contacting the server', (
    tester,
  ) async {
    final session = SessionController(
      authService: AuthService(baseUrl: 'http://127.0.0.1:1/api/v1'),
      store: _MemorySessionStore(),
    );
    await session.initialize();

    await tester.pumpWidget(
      ChangeNotifierProvider<SessionController>.value(
        value: session,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );

    expect(find.text('Entrar na gestão'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();

    expect(
      find.text('Indique o nome de acesso e a palavra-passe.'),
      findsOneWidget,
    );
    expect(session.isLoggedIn, isFalse);
  });
}
