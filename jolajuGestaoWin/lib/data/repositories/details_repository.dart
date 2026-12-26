import '../../core/utils/formats.dart';
import '../local/app_database.dart';
import '../models/bottle.dart';
import '../models/client.dart';
import '../models/delivery.dart';
import '../models/finance.dart';
import '../models/order.dart';

/// Resumo de um cliente para a página de detalhes.
class ClientDetails {
  const ClientDetails({
    required this.client,
    required this.ordersTotal,
    required this.ordersOpen,
    required this.spent,
    required this.bottlesDelivered,
    required this.bottlesHeld,
    required this.lastDelivery,
    required this.orders,
    required this.deliveries,
    required this.movements,
  });

  final Client client;
  final int ordersTotal;
  final int ordersOpen;

  /// Soma das entradas financeiras do cliente.
  final double spent;
  final int bottlesDelivered;

  /// Garrafões da empresa em posse do cliente.
  final int bottlesHeld;
  final DateTime? lastDelivery;
  final List<Order> orders;
  final List<Delivery> deliveries;
  final List<FinanceMovement> movements;
}

/// Resumo de um entregador para a página de detalhes.
class CourierDetails {
  const CourierDetails({
    required this.todayAssigned,
    required this.todayDone,
    required this.monthDone,
    required this.monthFailed,
    required this.monthTotal,
    required this.monthCollected,
    required this.monthBottles,
    required this.stock,
    required this.deliveries,
  });

  final int todayAssigned;
  final int todayDone;
  final int monthDone;
  final int monthFailed;

  /// Entregas do mês, sem as canceladas.
  final int monthTotal;
  final double monthCollected;
  final int monthBottles;

  /// Garrafões que o entregador tem consigo.
  final BottleBalance? stock;

  /// Últimas entregas atribuídas, as mais recentes primeiro.
  final List<Delivery> deliveries;

  double? get successRate => monthTotal == 0 ? null : monthDone / monthTotal;
}

class DetailsRepository {
  DetailsRepository({required this.database});

  final AppDatabase database;

  static const _done = "('CONCLUIDA', 'PARCIAL')";
  static const _openOrder =
      "('NOVA', 'CONFIRMADA', 'EM_PREPARACAO', 'EM_ENTREGA')";

  Future<ClientDetails?> client(String clientId) async {
    final db = database.db;
    final rows = await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [clientId],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final totals = (await db.rawQuery(
      'SELECT COUNT(*) AS total, '
      'SUM(CASE WHEN status IN $_openOrder THEN 1 ELSE 0 END) AS open '
      'FROM orders WHERE client_id = ?',
      [clientId],
    )).first;
    final delivered = (await db.rawQuery(
      'SELECT COALESCE(SUM(amount_collected), 0) AS spent, '
      'COALESCE(SUM(bottles_delivered), 0) AS bottles, '
      'MAX(completed_at) AS last '
      'FROM deliveries WHERE client_id = ? AND status IN $_done',
      [clientId],
    )).first;
    // Pago = entradas do cliente nas finanças (subscrições, vendas, pedidos).
    final paid = (await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS paid FROM finance_movements '
      "WHERE client_id = ? AND movement_type = 'ENTRADA'",
      [clientId],
    )).first;
    final balance = (await db.rawQuery(
      'SELECT COALESCE(SUM(full_count + empty_count), 0) AS held '
      "FROM bottle_balances WHERE holder_type = 'CLIENTE' AND holder_id = ?",
      [clientId],
    )).first;

    final orders = await db.query(
      'orders',
      where: 'client_id = ?',
      whereArgs: [clientId],
      orderBy: 'created_at DESC',
      limit: 10,
    );
    final deliveries = await db.query(
      'deliveries',
      where: 'client_id = ?',
      whereArgs: [clientId],
      orderBy: 'scheduled_at DESC',
      limit: 10,
    );
    final movements = await db.query(
      'finance_movements',
      where: 'client_id = ?',
      whereArgs: [clientId],
      orderBy: 'occurred_at DESC',
      limit: 10,
    );

    return ClientDetails(
      client: Client.fromDbMap(rows.single),
      ordersTotal: (totals['total'] as num?)?.toInt() ?? 0,
      ordersOpen: (totals['open'] as num?)?.toInt() ?? 0,
      spent: (paid['paid'] as num?)?.toDouble() ?? 0,
      bottlesDelivered: (delivered['bottles'] as num?)?.toInt() ?? 0,
      bottlesHeld: (balance['held'] as num?)?.toInt() ?? 0,
      lastDelivery: DateTime.tryParse(delivered['last']?.toString() ?? ''),
      orders: orders.map(Order.fromDbMap).toList(),
      deliveries: deliveries.map(Delivery.fromDbMap).toList(),
      movements: movements.map(FinanceMovement.fromDbMap).toList(),
    );
  }

  Future<CourierDetails> courier({
    required String courierId,
    required String courierName,
    DateTime? now,
  }) async {
    final db = database.db;
    final clock = (now ?? DateTime.now()).toUtc();
    final luanda = Formats.toLuanda(clock);
    const offset = Duration(hours: 1);
    final dayStart = DateTime.utc(
      luanda.year,
      luanda.month,
      luanda.day,
    ).subtract(offset);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final monthStart = DateTime.utc(luanda.year, luanda.month).subtract(offset);

    // Entregas antigas podem ter só o nome do entregador.
    const mine =
        '(courier_id = ? OR (courier_id IS NULL AND courier_name = ?))';
    final who = [courierId, courierName];

    final today = (await db.rawQuery(
      'SELECT COUNT(*) AS total, '
      'SUM(CASE WHEN status IN $_done THEN 1 ELSE 0 END) AS done '
      "FROM deliveries WHERE $mine AND status != 'CANCELADA' "
      'AND scheduled_at >= ? AND scheduled_at < ?',
      [...who, dayStart.toIso8601String(), dayEnd.toIso8601String()],
    )).first;
    final month = (await db.rawQuery(
      'SELECT COUNT(*) AS total, '
      'SUM(CASE WHEN status IN $_done THEN 1 ELSE 0 END) AS done, '
      "SUM(CASE WHEN status = 'FALHADA' THEN 1 ELSE 0 END) AS failed, "
      'COALESCE(SUM(amount_collected), 0) AS collected, '
      'COALESCE(SUM(bottles_delivered), 0) AS bottles '
      "FROM deliveries WHERE $mine AND status != 'CANCELADA' "
      'AND scheduled_at >= ? AND scheduled_at < ?',
      [...who, monthStart.toIso8601String(), dayEnd.toIso8601String()],
    )).first;
    final stock = await db.query(
      'bottle_balances',
      where:
          "holder_type = 'ENTREGADOR' AND (holder_id = ? OR holder_name = ?)",
      whereArgs: who,
      limit: 1,
    );
    final recent = await db.query(
      'deliveries',
      where: mine,
      whereArgs: who,
      orderBy: 'scheduled_at DESC',
      limit: 15,
    );

    int count(Map<String, Object?> row, String key) =>
        (row[key] as num?)?.toInt() ?? 0;

    return CourierDetails(
      todayAssigned: count(today, 'total'),
      todayDone: count(today, 'done'),
      monthDone: count(month, 'done'),
      monthFailed: count(month, 'failed'),
      monthTotal: count(month, 'total'),
      monthCollected: (month['collected'] as num?)?.toDouble() ?? 0,
      monthBottles: count(month, 'bottles'),
      stock: stock.isEmpty ? null : BottleBalance.fromDbMap(stock.single),
      deliveries: recent.map(Delivery.fromDbMap).toList(),
    );
  }
}
