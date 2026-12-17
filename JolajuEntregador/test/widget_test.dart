import 'dart:async';

import 'support/fake_remote_api_service.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:jolaju_entregador/core/theme/app_theme.dart';
import 'package:jolaju_entregador/data/models/delivery.dart';
import 'package:jolaju_entregador/data/repositories/delivery_repository.dart';
import 'package:jolaju_entregador/data/services/local_storage_service.dart';
import 'package:jolaju_entregador/main.dart';
import 'package:jolaju_entregador/screens/deliveries_screen.dart';
import 'package:jolaju_entregador/services/biometric_service.dart';
import 'package:jolaju_entregador/services/connectivity_service.dart';
import 'package:jolaju_entregador/state/auth_controller.dart';
import 'package:jolaju_entregador/state/connectivity_controller.dart';
import 'package:jolaju_entregador/state/delivery_controller.dart';
import 'package:jolaju_entregador/widgets/delivery_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeBiometricService implements BiometricService {
  FakeBiometricService({this.available = true, this.shouldAuthenticate = true});

  final bool available;
  final bool shouldAuthenticate;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    return BiometricAuthResult(
      authenticated: shouldAuthenticate,
      errorMessage: shouldAuthenticate ? null : 'Falha na biometria',
    );
  }
}

class FailingPushRemoteApi extends MockRemoteApiService {
  FailingPushRemoteApi() : super(simulatedDelay: Duration.zero);

  @override
  Future<Set<String>> pushDeliveryUpdates(List<Delivery> updates) async {
    throw Exception('Sem rede ao enviar alterações');
  }
}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({bool initialOnline = true})
    : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    _online = value;
    if (!_controller.isClosed) {
      _controller.add(value);
    }
  }

  @override
  Future<bool> checkIsOnline() async => _online;

  @override
  Stream<bool> get onStatusChanged => _controller.stream;

  @override
  void dispose() {
    _controller.close();
  }
}

Future<LocalStorageService> _createTestStorage() async {
  final storage = await LocalStorageService.create(
    factory: databaseFactoryFfi,
    dbPath: inMemoryDatabasePath,
    singleInstance: false,
  );
  addTearDown(storage.close);
  return storage;
}

Future<
  ({
    AuthController auth,
    DeliveryController delivery,
    ConnectivityController connectivity,
    FakeConnectivityService fakeConnectivity,
  })
>
_buildAppState({
  bool biometricAvailable = true,
  bool biometricShouldSucceed = true,
  bool initialOnline = true,
}) async {
  final localStorage = await _createTestStorage();
  final remoteApi = MockRemoteApiService(simulatedDelay: Duration.zero);
  final biometricService = FakeBiometricService(
    available: biometricAvailable,
    shouldAuthenticate: biometricShouldSucceed,
  );
  final fakeConnectivity = FakeConnectivityService(
    initialOnline: initialOnline,
  );
  final repository = DeliveryRepository(
    localStorage: localStorage,
    remoteApi: remoteApi,
  );

  final auth = AuthController(
    localStorage: localStorage,
    remoteApi: remoteApi,
    biometricService: biometricService,
  );
  final connectivity = ConnectivityController(service: fakeConnectivity);
  addTearDown(connectivity.dispose);

  await Future.wait([auth.initialize(), connectivity.initialize()]);

  final delivery = DeliveryController(repository: repository);
  return (
    auth: auth,
    delivery: delivery,
    connectivity: connectivity,
    fakeConnectivity: fakeConnectivity,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  testWidgets('exibe a data remarcada no cartão de entrega pendente', (
    WidgetTester tester,
  ) async {
    final delivery = Delivery(
      id: 'scheduled-1',
      nomeCliente: 'Cliente Remarcado',
      telefone: '900000000',
      tipoMorada: TipoMorada.moradiaSimplex,
      quadra: '12',
      numeroCasa: '4',
      galaoAtual: 'GL-100',
      galaoReceber: 'GL-200',
      status: DeliveryStatus.pendente,
      dataAgendada: DateTime(2026, 12, 10),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeliveryCard(delivery: delivery, onTap: () {}),
        ),
      ),
    );

    expect(find.text('Remarcada para 10/12/2026'), findsOneWidget);
  });

  group('Visualização dinâmica das moradas', () {
    test('Moradia Simplex exibe apenas Quadra e Casa', () {
      const simplex = Delivery(
        id: '1',
        nomeCliente: 'Domingos',
        telefone: '912330198',
        tipoMorada: TipoMorada.moradiaSimplex,
        quadra: 'A',
        predio: '99',
        apartamento: '101',
        numeroCasa: '27',
        galaoAtual: 'GL-1',
        galaoReceber: 'GL-2',
      );

      expect(simplex.enderecoFormatado, 'Quadra A • Casa 27');
      expect(simplex.enderecoFormatado.contains('Prédio'), isFalse);
      expect(simplex.enderecoFormatado.contains('Apt'), isFalse);
    });

    test('Duplex exibe apenas Quadra e Casa', () {
      const duplex = Delivery(
        id: '2',
        nomeCliente: 'Helena',
        telefone: '934771004',
        tipoMorada: TipoMorada.duplex,
        quadra: 'C',
        predio: '10',
        apartamento: '202',
        numeroCasa: '15',
        galaoAtual: 'GL-3',
        galaoReceber: 'GL-4',
      );

      expect(duplex.enderecoFormatado, 'Quadra C • Casa 15');
      expect(duplex.enderecoFormatado.contains('Prédio'), isFalse);
      expect(duplex.enderecoFormatado.contains('Apt'), isFalse);
    });

    test('Prédio exibe Quadra, Prédio e Apartamento', () {
      const predio = Delivery(
        id: '3',
        nomeCliente: 'Mariana',
        telefone: '923512840',
        tipoMorada: TipoMorada.predio,
        quadra: 'B',
        predio: '14',
        apartamento: '302',
        galaoAtual: 'GL-5',
        galaoReceber: 'GL-6',
      );

      expect(predio.enderecoFormatado, 'Quadra B • Prédio 14 • Apt 302');
    });
  });

  group(
    'DeliveryRepository SQLite offline, recolha, motivo obrigatório e sync',
    () {
      test(
        'regista recolha de garrafões vazios no SQLite e sincroniza',
        () async {
          final localStorage = await _createTestStorage();
          final repository = DeliveryRepository(
            localStorage: localStorage,
            remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
          );

          final initial = await repository.loadDeliveries(driverId: 'drv-01');
          expect(initial.isNotEmpty, isTrue);

          final afterDelivery = await repository.markAsDelivered(
            driverId: 'drv-01',
            deliveryId: 'ent-103',
            galaoesVaziosRecolhidos: ['GL-1520', 'GL-1521'],
          );
          final updated = afterDelivery.firstWhere((d) => d.id == 'ent-103');
          expect(updated.status, DeliveryStatus.entregue);
          expect(updated.garrafaoVazioRecolhido, isTrue);
          expect(updated.qtdGarrafoesVaziosRecolhidos, 2);
          expect(updated.galaoesVaziosRecolhidos, ['GL-1520', 'GL-1521']);
          expect(updated.isSynced, isFalse);

          // Confirma persistência real no SQLite relendo diretamente da base
          final persisted = await localStorage.getDeliveries('drv-01');
          final persistedItem = persisted.firstWhere((d) => d.id == 'ent-103');
          expect(persistedItem.status, DeliveryStatus.entregue);
          expect(persistedItem.qtdGarrafoesVaziosRecolhidos, 2);
          expect(persistedItem.galaoesVaziosRecolhidos, ['GL-1520', 'GL-1521']);
          expect(persistedItem.codigosGalaoesRegistados, [
            'GL-1520',
            'GL-1521',
          ]);

          final syncResponse = await repository.syncWithServer(
            driverId: 'drv-01',
          );
          expect(syncResponse.result.pushedCount, 1);
          expect(syncResponse.result.newDeliveriesCount, 1);
          expect(syncResponse.deliveries.every((d) => d.isSynced), isTrue);
        },
      );

      test('cliente anônimo exige um vazio por cada cheio entregue', () async {
        final localStorage = await _createTestStorage();
        final repository = DeliveryRepository(
          localStorage: localStorage,
          remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
        );
        final deliveries = await repository.loadDeliveries(driverId: 'drv-01');
        final delivery = deliveries.firstWhere((item) => item.id == 'ent-103');
        await localStorage.updateDelivery(
          'drv-01',
          delivery.copyWith(
            customerType: 'ANONIMO',
            qtdGarrafoes: 2,
            galaoesRegistados: const ['GL-1520', 'GL-1521'],
          ),
        );

        await expectLater(
          repository.markAsDelivered(
            driverId: 'drv-01',
            deliveryId: 'ent-103',
            galaoesVaziosRecolhidos: const ['GL-1520'],
          ),
          throwsArgumentError,
        );

        final completed = await repository.markAsDelivered(
          driverId: 'drv-01',
          deliveryId: 'ent-103',
          galaoesVaziosRecolhidos: const ['GL-1520', 'GL-1521'],
        );
        expect(
          completed.firstWhere((item) => item.id == 'ent-103').status,
          DeliveryStatus.entregue,
        );
      });

      test('falha ao enviar não impede receber alterações da gestão', () async {
        final localStorage = await _createTestStorage();
        final repository = DeliveryRepository(
          localStorage: localStorage,
          remoteApi: FailingPushRemoteApi(),
        );

        await repository.loadDeliveries(driverId: 'drv-01');
        await repository.markAsDelivered(
          driverId: 'drv-01',
          deliveryId: 'ent-103',
          galaoesVaziosRecolhidos: const [],
        );

        final syncResponse = await repository.syncWithServer(
          driverId: 'drv-01',
        );

        // O que não foi enviado fica pendente no telemóvel...
        expect(syncResponse.result.pushedCount, 0);
        final local = syncResponse.deliveries.firstWhere(
          (d) => d.id == 'ent-103',
        );
        expect(local.status, DeliveryStatus.entregue);
        expect(local.isSynced, isFalse);

        // ...mas as novidades da gestão continuam a chegar.
        expect(syncResponse.deliveries.any((d) => d.id == 'ent-106'), isTrue);
      });

      test(
        'exige motivo obrigatório ao registar entrega não realizada',
        () async {
          final localStorage = await _createTestStorage();
          final repository = DeliveryRepository(
            localStorage: localStorage,
            remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
          );

          await repository.loadDeliveries(driverId: 'drv-01');

          expect(
            () => repository.markAsNotDelivered(
              driverId: 'drv-01',
              deliveryId: 'ent-102',
              motivo: '   ',
            ),
            throwsArgumentError,
          );
        },
      );

      test('isola armazenamento SQLite e sync por entregador', () async {
        final localStorage = await _createTestStorage();
        final repository = DeliveryRepository(
          localStorage: localStorage,
          remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
        );

        await repository.loadDeliveries(driverId: 'drv-01');
        await repository.markAsDelivered(
          driverId: 'drv-01',
          deliveryId: 'ent-101',
          galaoesVaziosRecolhidos: ['GL-1042'],
        );

        final drv2List = await repository.loadDeliveries(driverId: 'drv-02');
        final drv2Item = drv2List.firstWhere((d) => d.id == 'ent-101');
        expect(drv2Item.status, DeliveryStatus.pendente);
        expect(drv2Item.isSynced, isTrue);
      });

      test('impede recolher galões fora do registo do cliente', () async {
        final localStorage = await _createTestStorage();
        final repository = DeliveryRepository(
          localStorage: localStorage,
          remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
        );

        await repository.loadDeliveries(driverId: 'drv-01');
        await expectLater(
          repository.markAsDelivered(
            driverId: 'drv-01',
            deliveryId: 'ent-101',
            galaoesVaziosRecolhidos: ['GL-1042', 'GL-9999'],
          ),
          throwsArgumentError,
        );
      });

      test('remarca entrega e preserva a data no SQLite e após sync', () async {
        final localStorage = await _createTestStorage();
        final repository = DeliveryRepository(
          localStorage: localStorage,
          remoteApi: MockRemoteApiService(simulatedDelay: Duration.zero),
        );

        await repository.loadDeliveries(driverId: 'drv-01');
        final now = DateTime.now();
        final scheduledDate = DateTime(now.year, now.month, now.day + 3);

        final updated = await repository.rescheduleDelivery(
          driverId: 'drv-01',
          deliveryId: 'ent-101',
          scheduledDate: scheduledDate,
        );
        final rescheduled = updated.firstWhere((d) => d.id == 'ent-101');
        expect(rescheduled.status, DeliveryStatus.pendente);
        expect(rescheduled.dataAgendada, scheduledDate);
        expect(rescheduled.isSynced, isFalse);

        final persisted = await localStorage.getDeliveries('drv-01');
        expect(
          persisted.firstWhere((d) => d.id == 'ent-101').dataAgendada,
          scheduledDate,
        );

        final syncResponse = await repository.syncWithServer(
          driverId: 'drv-01',
        );
        final synced = syncResponse.deliveries.firstWhere(
          (d) => d.id == 'ent-101',
        );
        expect(synced.dataAgendada, scheduledDate);
        expect(synced.status, DeliveryStatus.pendente);
        expect(synced.isSynced, isTrue);
      });
    },
  );

  group('Jolaju Entregador UI flow', () {
    testWidgets(
      'Login, visualização de moradas, entrega com recolha de vazio, histórico e sync',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final state = await _buildAppState();

        await tester.pumpWidget(
          JolajuEntregadorApp(
            authController: state.auth,
            deliveryController: state.delivery,
            connectivityController: state.connectivity,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nome de utilizador'),
          'carlos',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Senha'),
          '1234',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Entrar'));
        await tester.pumpAndSettle();

        expect(find.text('Carlos Mateus'), findsOneWidget);
        expect(find.text('Centralidade'), findsNothing);
        expect(find.text('Quadras A–D'), findsNothing);
        expect(find.text('ROTA DE ENTREGA'), findsNothing);
        expect(find.text('Resumo da rota'), findsNothing);
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('Resumo das entregas'), findsOneWidget);
        expect(find.text('Por efetuar'), findsOneWidget);
        expect(find.text('Entregas feitas'), findsOneWidget);
        expect(find.text('Não realizadas'), findsOneWidget);
        expect(find.text('Garrafões recolhidos'), findsOneWidget);
        expect(find.text('Últimos garrafões recolhidos'), findsNothing);
        expect(find.text('Cliente: Beatriz António'), findsNothing);
        expect(find.text('GL-0610'), findsNothing);

        await tester.tap(find.text('Entregas feitas'));
        await tester.pumpAndSettle();
        expect(find.text('Entregas feitas'), findsOneWidget);
        expect(find.text('Histórico de Entregas'), findsNothing);
        expect(
          tester.widget<AppBar>(find.byType(AppBar).first).backgroundColor,
          AppTheme.successGreen,
        );
        expect(find.text('Beatriz António'), findsOneWidget);
        expect(find.text('Mateus Jacinto'), findsNothing);

        await tester.tap(find.byTooltip('Voltar ao resumo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Não realizadas'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppBar>(find.byType(AppBar).first).backgroundColor,
          AppTheme.errorRed,
        );
        expect(find.text('Mateus Jacinto'), findsOneWidget);
        expect(find.text('Beatriz António'), findsNothing);

        await tester.tap(find.byTooltip('Voltar ao resumo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Garrafões recolhidos'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<AppBar>(find.byType(AppBar).first).backgroundColor,
          AppTheme.primaryBlue,
        );
        expect(find.text('Beatriz António'), findsOneWidget);
        expect(find.text('GL-0610'), findsOneWidget);
        expect(find.text('Mateus Jacinto'), findsNothing);

        await tester.tap(find.byTooltip('Voltar ao resumo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Por efetuar'));
        await tester.pumpAndSettle();
        expect(find.text('Quadra B • Prédio 14 • Apt 302'), findsOneWidget);
        await tester.tap(find.byTooltip('Voltar ao resumo'));
        await tester.pumpAndSettle();

        // Navega para Entregas atribuídas
        await tester.tap(find.text('Entregas').last);
        await tester.pumpAndSettle();

        expect(find.text('Quadra B • Prédio 14 • Apt 302'), findsOneWidget);
        expect(find.text('Quadra A • Casa 27'), findsOneWidget);

        final deliveriesListScrollable = find
            .descendant(
              of: find.byType(DeliveriesScreen),
              matching: find.byType(Scrollable),
            )
            .last;

        await tester.scrollUntilVisible(
          find.text('Helena Tavares'),
          200,
          scrollable: deliveriesListScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Quadra C • Casa 15'), findsOneWidget);

        // Abre detalhes de Duplex (Helena Tavares) -> apenas Quadra e Casa
        await tester.tap(find.text('Helena Tavares'));
        await tester.pumpAndSettle();

        expect(find.text('Duplex'), findsOneWidget);
        expect(find.text('Casa'), findsOneWidget);
        expect(find.text('Prédio'), findsNothing);
        expect(
          find.widgetWithText(CheckboxListTile, 'GL-1520'),
          findsOneWidget,
        );
        expect(find.text('GL-2144'), findsOneWidget);
        expect(find.text('Adiar e remarcar data'), findsOneWidget);

        expect(find.byIcon(Icons.add_circle_outline), findsNothing);
        await tester.tap(find.widgetWithText(CheckboxListTile, 'GL-1520'));
        await tester.tap(find.widgetWithText(CheckboxListTile, 'GL-1521'));
        await tester.pumpAndSettle();

        final entregarButton = find.widgetWithText(ElevatedButton, 'Entregar');
        await tester.ensureVisible(entregarButton);
        await tester.tap(entregarButton);
        await tester.pumpAndSettle();

        expect(
          find.text('Galões vazios recolhidos: GL-1520, GL-1521'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Confirmar'));
        await tester.pumpAndSettle();

        expect(find.text('Entrega concluída'), findsOneWidget);
        expect(
          find.text('Garrafões vazios recolhidos: 2 (GL-1520, GL-1521)'),
          findsOneWidget,
        );
        expect(state.delivery.unsyncedCount, 0);

        // A entrega é sincronizada automaticamente quando há ligação.
        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(find.text('Helena Tavares'), findsNothing);
        expect(
          find.text('1 alteração(ões) pendente(s) de sincronização'),
          findsNothing,
        );
        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Garrafões recolhidos'));
        await tester.pumpAndSettle();
        expect(find.text('GL-1521'), findsOneWidget);
        expect(find.text('Cliente: Helena Tavares'), findsOneWidget);
        await tester.tap(find.text('GL-1521'));
        await tester.pumpAndSettle();
        expect(find.text('Detalhes da recolha'), findsOneWidget);
        expect(find.text('Data da recolha'), findsOneWidget);
        expect(find.text('Motivo / observação'), findsOneWidget);
        expect(
          find.text('Duplex de esquina, deixar garrafão vazio na varanda.'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Voltar ao resumo'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Entregas').last);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Fernando Lopes'),
          -200,
          scrollable: deliveriesListScrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Fernando Lopes'), findsOneWidget);

        // Navega para Histórico de Entregas
        await tester.tap(find.text('Histórico').last);
        await tester.pumpAndSettle();

        expect(find.text('Histórico de Entregas'), findsOneWidget);
        expect(find.text('Helena Tavares'), findsOneWidget);
      },
    );

    testWidgets(
      'Detecta perda e retorno de internet e bloqueia sync quando offline',
      (WidgetTester tester) async {
        final state = await _buildAppState(initialOnline: true);

        await tester.pumpWidget(
          JolajuEntregadorApp(
            authController: state.auth,
            deliveryController: state.delivery,
            connectivityController: state.connectivity,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nome de utilizador'),
          'carlos',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Senha'),
          '1234',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Entrar'));
        await tester.pumpAndSettle();

        expect(find.text('Online'), findsOneWidget);

        // Simula perda de conexão à internet
        state.fakeConnectivity.setOnline(false);
        await tester.pumpAndSettle();

        expect(find.text('Offline'), findsOneWidget);
        expect(
          find.text('Sem ligação à internet • Modo offline ativo'),
          findsOneWidget,
        );

        // Tentar sincronizar offline exibe aviso sem sincronizar
        await tester.tap(find.byTooltip('Sem ligação à internet').first);
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Sem ligação à internet. As alterações continuam guardadas localmente.',
          ),
          findsOneWidget,
        );

        // Simula retorno da internet e sincroniza normalmente
        state.fakeConnectivity.setOnline(true);
        await tester.pumpAndSettle();

        expect(find.text('Online'), findsOneWidget);
        await tester.tap(find.byTooltip('Sincronizar sistema').first);
        await tester.pumpAndSettle();

        expect(find.textContaining('Sistema sincronizado'), findsOneWidget);
      },
    );

    testWidgets('Exige motivo obrigatório ao registar entrega não realizada', (
      WidgetTester tester,
    ) async {
      final state = await _buildAppState();

      await tester.pumpWidget(
        JolajuEntregadorApp(
          authController: state.auth,
          deliveryController: state.delivery,
          connectivityController: state.connectivity,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome de utilizador'),
        'carlos',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Senha'),
        '1234',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Entrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Entregas').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mariana Sebastião'));
      await tester.pumpAndSettle();

      final notDeliveredBtn = find.widgetWithText(
        OutlinedButton,
        'Entrega não realizada',
      );
      await tester.ensureVisible(notDeliveredBtn);
      await tester.tap(notDeliveredBtn);
      await tester.pumpAndSettle();

      // Tenta registar sem informar motivo -> erro de validação obrigatório
      await tester.tap(find.widgetWithText(ElevatedButton, 'Registar motivo'));
      await tester.pumpAndSettle();
      expect(find.text('Informe o motivo obrigatório'), findsOneWidget);

      // Seleciona motivo obrigatório e confirma
      await tester.tap(find.text('Cliente ausente'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Registar motivo'));
      await tester.pumpAndSettle();

      expect(find.text('Entrega não realizada'), findsOneWidget);
      expect(find.text('Motivo: Cliente ausente'), findsOneWidget);
    });

    testWidgets('Permite login com biometria após ativar na sessão anterior', (
      WidgetTester tester,
    ) async {
      final state = await _buildAppState();

      await tester.pumpWidget(
        JolajuEntregadorApp(
          authController: state.auth,
          deliveryController: state.delivery,
          connectivityController: state.connectivity,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome de utilizador'),
        'carlos',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Senha'),
        '1234',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Entrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.account_circle_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terminar sessão'));
      await tester.pumpAndSettle();

      final bioButton = find.text('Entrar com Biometria (carlos)');
      expect(bioButton, findsOneWidget);

      await tester.ensureVisible(bioButton);
      await tester.pumpAndSettle();
      await tester.tap(bioButton);
      await tester.pumpAndSettle();

      expect(find.text('Centralidade'), findsOneWidget);
      expect(find.text('Quadras A–D'), findsOneWidget);
    });
  });
}
