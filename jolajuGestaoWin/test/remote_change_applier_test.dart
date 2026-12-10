import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/models/delivery.dart';
import 'package:jolaju_gestao_win/data/models/finance.dart';
import 'package:jolaju_gestao_win/data/models/order.dart';
import 'package:jolaju_gestao_win/data/sync/remote_change_applier.dart';

Map<String, dynamic> _change(String type, Map<String, dynamic> data) => {
      'server_sequence': 1,
      'entity_type': type,
      'entity_id': data['id'],
      'operation': 'UPDATED',
      'data': data,
    };

void main() {
  late AppDatabase database;
  late RemoteChangeApplier applier;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    database = await AppDatabase.openInMemory();
    applier = RemoteChangeApplier(database: database);
  });

  tearDown(() => database.close());

  test('aplica cliente, encomenda, entrega e pagamento com nomes resolvidos', () async {
    await applier.apply(_change('CLIENT', {
      'id': 'c1',
      'code': 'CLI-000001',
      'name': 'Ana Silva',
      'phone': '+244923000000',
      'block': 'B1',
      'residenceType': 'CASA',
      'locationReference': 'Junto à escola',
      'status': 'ATIVO',
      'source': 'PORTA_A_PORTA',
      'consentOperational': true,
      'createdAt': '2026-12-01T10:00:00Z',
      'updatedAt': '2026-12-01T10:00:00Z',
    }));
    await applier.apply(_change('ORDER', {
      'id': 'o1',
      'code': 'ENC-000001',
      'clientId': 'c1',
      'status': 'RASCUNHO',
      'totalAmount': 3000,
      'createdAt': '2026-12-08T08:00:00Z',
      'updatedAt': '2026-12-08T08:00:00Z',
      'items': [
        {'description': 'Garrafão 20L', 'quantity': 2},
      ],
    }));
    await applier.apply(_change('DELIVERY', {
      'id': 'd1',
      'code': 'ENT-000001',
      'orderId': 'o1',
      'status': 'PENDENTE',
      'scheduledFor': '2026-12-08T14:00:00Z',
      'createdAt': '2026-12-08T08:00:00Z',
      'updatedAt': '2026-12-08T08:00:00Z',
      'items': [
        {'description': 'Garrafão 20L', 'quantityOrdered': 2, 'quantityDelivered': 0},
      ],
    }));
    await applier.apply(_change('FINANCIAL_MOVEMENT', {
      'id': 'm1',
      'movementType': 'ENTRADA',
      'amount': 3000,
      'occurredAt': '2026-12-08T15:00:00Z',
      'description': 'Pagamento entrega ENT-000001',
      'paymentMethod': 'MULTICAIXA',
      'orderId': 'o1',
      'deliveryId': 'd1',
      'createdOffline': false,
    }));

    final order = Order.fromDbMap((await database.db.query('orders')).single);
    expect(order.status, OrderStatus.nova);
    expect(order.clientName, 'Ana Silva');
    expect(order.bottlesFull, 2);
    expect(order.description, '2× Garrafão 20L');
    expect(order.deliveryId, 'd1');

    final delivery =
        Delivery.fromDbMap((await database.db.query('deliveries')).single);
    expect(delivery.status, DeliveryStatus.agendada);
    expect(delivery.clientName, 'Ana Silva');
    expect(delivery.amountCollected, 3000);

    final movement =
        FinanceMovement.fromDbMap((await database.db.query('finance_movements')).single);
    expect(movement.category, 'Sem categoria');
    expect(movement.paymentMethod, PaymentMethod.multicaixa);
  });

  test('ocorrência do servidor substitui a conta provisória criada localmente', () async {
    await database.db.insert('payables', {
      'id': 'p1',
      'name': 'Renda',
      'payee': 'Senhorio',
      'category': 'Renda',
      'payable_type': 'FIXA',
      'estimated_amount': 50000,
      'due_date': '2026-12-10T00:00:00Z',
      'alert_date': '2026-12-07T00:00:00Z',
      'status': 'PENDENTE',
      'created_at': '2026-12-01T00:00:00Z',
    });

    await applier.apply(_change('FINANCE_CATEGORY', {
      'id': 'cat1',
      'name': 'Renda',
      'type': 'SAIDA',
    }));
    await applier.apply(_change('PAYABLE', {
      'id': 'p1',
      'name': 'Renda do armazém',
      'payee': 'Senhorio',
      'categoryId': 'cat1',
      'payableType': 'FIXA',
      'recurrence': 'MENSAL',
      'active': true,
    }));
    await applier.apply(_change('PAYABLE_OCCURRENCE', {
      'id': 'occ1',
      'payableId': 'p1',
      'dueDate': '2026-12-10',
      'alertDate': '2026-12-07',
      'expectedAmount': 50000,
      'paidAmount': 20000,
      'status': 'PENDENTE',
      'createdAt': '2026-12-01T00:00:00Z',
    }));

    final rows = await database.db.query('payables');
    expect(rows, hasLength(1));
    final payable = Payable.fromDbMap(rows.single);
    expect(payable.id, 'occ1');
    expect(payable.serverPayableId, 'p1');
    expect(payable.name, 'Renda do armazém');
    expect(payable.category, 'Renda');
    expect(payable.outstanding, 30000);
  });

  test('ignora tipos desconhecidos', () async {
    expect(await applier.apply(_change('BOTTLE', {'id': 'b1'})), isFalse);
  });
}
