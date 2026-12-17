import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/core/errors/app_exception.dart';
import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/client.dart';
import 'package:jolaju_gestao_win/data/models/finance.dart';
import 'package:jolaju_gestao_win/data/outbox/outbox_service.dart';
import 'package:jolaju_gestao_win/data/repositories/order_repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test(
    'anonymous order records full payment and matching empty bottles',
    () async {
      final database = await AppDatabase.openInMemory();
      addTearDown(database.close);
      final outbox = OutboxService(database: database);
      final repository = OrderRepository(database: database, outbox: outbox);
      final now = DateTime.now().toUtc();
      final client = Client(
        id: 'anonymous-client',
        code: 'CLI-000001',
        name: 'Cliente anônimo',
        phone: '244923456789',
        phoneRaw: '923456789',
        block: '1',
        residenceType: ResidenceType.casa,
        locationReference: 'Portão azul',
        status: ClientStatus.ativo,
        source: ClientSource.windows,
        consentOperational: true,
        consentMarketing: false,
        createdAt: now,
        updatedAt: now,
        syncStatus: 'PENDENTE',
        customerType: 'ANONIMO',
      );

      final order = await repository.createLocal(
        client: client,
        bottlesFull: 2,
        bottlesEmpty: 0,
        totalAmount: 1800,
        description: 'Água purificada 20L',
        paymentMethod: PaymentMethod.transferencia,
      );

      expect(order.bottlesEmpty, 2);
      final movement = (await database.db.query('finance_movements')).single;
      expect(movement['amount'], 1800);
      expect(movement['payment_method'], 'TRANSFERENCIA');
      expect(movement['order_id'], order.id);

      final event = (await outbox.pending()).single;
      final payload = Map<String, dynamic>.from(
        event.payload['payload'] as Map,
      );
      expect(payload['bottles_empty'], 2);
      expect(payload['payment_required'], isTrue);
      expect(
        (payload['payment'] as Map<String, dynamic>)['payment_method'],
        'TRANSFERENCIA',
      );
    },
  );

  test('anonymous order requires payment method', () async {
    final database = await AppDatabase.openInMemory();
    addTearDown(database.close);
    final outbox = OutboxService(database: database);
    final repository = OrderRepository(database: database, outbox: outbox);
    final now = DateTime.now().toUtc();
    final client = Client(
      id: 'anonymous-client',
      code: 'CLI-000001',
      name: 'Cliente anônimo',
      phone: '244923456789',
      phoneRaw: '923456789',
      block: '1',
      residenceType: ResidenceType.casa,
      locationReference: 'Portão azul',
      status: ClientStatus.ativo,
      source: ClientSource.windows,
      consentOperational: true,
      consentMarketing: false,
      createdAt: now,
      updatedAt: now,
      syncStatus: 'PENDENTE',
      customerType: 'ANONIMO',
    );

    await expectLater(
      repository.createLocal(
        client: client,
        bottlesFull: 1,
        bottlesEmpty: 0,
        totalAmount: 900,
        description: 'Água purificada 20L',
      ),
      throwsA(isA<AppException>()),
    );
    expect(await database.count('orders'), 0);
    expect(await outbox.pendingCount(), 0);
  });
}
