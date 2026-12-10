import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jolaju_gestao_win/data/local/app_database.dart';
import 'package:jolaju_gestao_win/data/outbox/outbox_service.dart';
import 'package:jolaju_gestao_win/data/repositories/bottle_repository.dart';
import 'package:jolaju_gestao_win/data/repositories/dashboard_repository.dart';
import 'package:jolaju_gestao_win/data/repositories/finance_repository.dart';

void main() {
  late AppDatabase database;
  late DashboardRepository repo;

  // 8 dez 2026, 10:00 em Luanda (09:00 UTC).
  final now = DateTime.utc(2026, 12, 8, 9);

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    database = await AppDatabase.openInMemory();
    final outbox = OutboxService(database: database, actor: OutboxActor());
    repo = DashboardRepository(
      database: database,
      finance: FinanceRepository(database: database, outbox: outbox),
      bottles: BottleRepository(database: database, outbox: outbox),
    );
  });

  tearDown(() => database.close());

  Future<void> delivery(String id, String status, DateTime at) {
    return database.db.insert('deliveries', {
      'id': id,
      'code': id,
      'order_id': 'o',
      'client_id': 'c',
      'status': status,
      'scheduled_at': at.toIso8601String(),
      'created_at': at.toIso8601String(),
      'updated_at': at.toIso8601String(),
    });
  }

  Future<void> movement(
    String id,
    String type,
    double amount,
    DateTime at,
    String category,
  ) {
    return database.db.insert('finance_movements', {
      'id': id,
      'movement_type': type,
      'amount': amount,
      'occurred_at': at.toIso8601String(),
      'category': category,
      'description': id,
      'payment_method': 'DINHEIRO',
      'responsible': 'x',
      'created_at': at.toIso8601String(),
    });
  }

  Future<void> payable(
    String id,
    DateTime due,
    DateTime alert, {
    double paid = 0,
  }) {
    return database.db.insert('payables', {
      'id': id,
      'name': id,
      'payee': 'p',
      'category': 'c',
      'payable_type': 'FIXA',
      'estimated_amount': 1000,
      'due_date': due.toIso8601String(),
      'alert_date': alert.toIso8601String(),
      'status': 'PENDENTE',
      'paid_amount': paid,
      'created_at': now.toIso8601String(),
    });
  }

  test('conta entregas do dia de Luanda e as em atraso', () async {
    await delivery('hoje-1', 'CONCLUIDA', DateTime.utc(2026, 12, 8, 8));
    await delivery('hoje-2', 'FALHADA', DateTime.utc(2026, 12, 8, 13));
    await delivery('hoje-3', 'AGENDADA', DateTime.utc(2026, 12, 8, 15));
    await delivery('hoje-cancelada', 'CANCELADA', DateTime.utc(2026, 12, 8, 16));
    // 23:30 UTC do dia 7 = 00:30 de dia 8 em Luanda: conta como hoje.
    await delivery('hoje-4', 'EM_ROTA', DateTime.utc(2026, 12, 7, 23, 30));
    await delivery('atraso', 'AGENDADA', DateTime.utc(2026, 12, 6, 10));
    await delivery('ontem-ok', 'CONCLUIDA', DateTime.utc(2026, 12, 7, 10));
    await delivery('amanha', 'AGENDADA', DateTime.utc(2026, 12, 9, 10));

    final data = await repo.load(now: now);
    expect(data.deliveriesToday, 5);
    expect(data.deliveriesDone, 1);
    expect(data.deliveriesFailed, 1);
    expect(data.deliveriesPending, 2);
    expect(data.deliveriesCancelled, 1);
    expect(data.lateDeliveries, 1);
    expect(data.todayDeliveries.map((d) => d.id).first, 'atraso');
  });

  test('agrega 6 meses, categorias do mês e ordena contas', () async {
    await movement(
      'dez-in',
      'ENTRADA',
      5000,
      DateTime.utc(2026, 12, 2),
      'Venda',
    );
    await movement(
      'dez-out-1',
      'SAIDA',
      1500,
      DateTime.utc(2026, 12, 3),
      'Combustível',
    );
    await movement(
      'dez-out-2',
      'SAIDA',
      500,
      DateTime.utc(2026, 12, 4),
      'Renda',
    );
    await movement(
      'set-in',
      'ENTRADA',
      2000,
      DateTime.utc(2026, 9, 15),
      'Venda',
    );
    await movement(
      'antigo',
      'ENTRADA',
      9999,
      DateTime.utc(2026, 5, 15),
      'Venda',
    );

    await payable(
      'futura',
      DateTime.utc(2026, 12, 30),
      DateTime.utc(2026, 12, 27),
    );
    await payable(
      'alerta',
      DateTime.utc(2026, 12, 10),
      DateTime.utc(2026, 12, 7),
    );
    await payable(
      'vencida',
      DateTime.utc(2026, 12, 1),
      DateTime.utc(2026, 11, 28),
      paid: 400,
    );

    final month = await repo.financePeriod(FinancePeriod.mes, now: now);
    expect(month.buckets, hasLength(31));
    expect(month.income, 5000);
    expect(month.expense, 2000);
    expect(month.result, 3000);
    expect(month.expensesByCategory.map((c) => c.category), [
      'Combustível',
      'Renda',
    ]);

    final year = await repo.financePeriod(FinancePeriod.ano, now: now);
    expect(year.buckets, hasLength(12));
    expect(year.buckets[8].income, 2000); // setembro
    expect(year.income, 5000 + 2000 + 9999);

    final data = await repo.load(now: now);
    expect(data.accumulatedBalance, 5000 + 2000 + 9999 - 2000);

    expect(data.openPayables.map((p) => p.id), ['vencida', 'alerta', 'futura']);
    expect(data.overduePayables, 1);
    expect(data.alertPayables, 1);
    expect(data.dueNext7Days, 1000);
    expect(data.dueNext30Days, 2000);
  });
}
