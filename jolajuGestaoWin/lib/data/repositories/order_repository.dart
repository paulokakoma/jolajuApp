import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../local/app_database.dart';
import '../models/client.dart';
import '../models/delivery.dart';
import '../models/finance.dart';
import '../models/order.dart';
import '../outbox/outbox_service.dart';

class OrderRepository {
  OrderRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  final Uuid _uuid = const Uuid();

  Future<List<Order>> list({
    OrderStatus? status,
    Set<OrderStatus>? statuses,
    String? query,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (status != null) {
      where.add('status = ?');
      args.add(status.code);
    }
    if (statuses != null && statuses.isNotEmpty) {
      where.add('status IN (${List.filled(statuses.length, '?').join(', ')})');
      args.addAll(statuses.map((s) => s.code));
    }
    final term = query?.trim();
    if (term != null && term.isNotEmpty) {
      where.add('(LOWER(client_name) LIKE ? OR LOWER(code) LIKE ?)');
      final like = '%${term.toLowerCase()}%';
      args.addAll([like, like]);
    }
    final rows = await database.db.query(
      'orders',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
      limit: 200,
    );
    return rows.map(Order.fromDbMap).toList();
  }

  Future<Order?> findById(String id) async {
    final rows = await database.db.query(
      'orders',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Order.fromDbMap(rows.first);
  }

  Future<List<Order>> forClient(String clientId) async {
    final rows = await database.db.query(
      'orders',
      where: 'client_id = ?',
      whereArgs: [clientId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Order.fromDbMap).toList();
  }

  Future<int> countOpen() async {
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM orders WHERE status NOT IN (?, ?)',
      [OrderStatus.concluida.code, OrderStatus.cancelada.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<int> countCreatedToday() async {
    final start = DateTime.now().toUtc();
    final startOfDay = DateTime.utc(start.year, start.month, start.day);
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM orders WHERE created_at >= ?',
      [startOfDay.toIso8601String()],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<Order> createLocal({
    required Client client,
    required int bottlesFull,
    required int bottlesEmpty,
    required double totalAmount,
    required String description,
    PaymentMethod? paymentMethod,
    String responsible = 'Gestão',
    String? notes,
    DateTime? scheduledAt,
    String? courierId,
    String? courierName,
  }) async {
    if (bottlesFull < 1) {
      throw const AppException(
        'Indique pelo menos um garrafão cheio.',
        code: 'INVALID_QUANTITY',
      );
    }
    if (totalAmount < 0) {
      throw const AppException(
        'O valor não pode ser negativo.',
        code: 'INVALID_AMOUNT',
      );
    }
    final anonymousClient = const {
      'ANONIMO',
      'INDEPENDENTE',
    }.contains(client.customerType);
    if (anonymousClient && paymentMethod == null) {
      throw const AppException(
        'Escolha o método de pagamento para o cliente anônimo.',
        code: 'PAYMENT_METHOD_REQUIRED',
      );
    }
    if (paymentMethod != null && totalAmount <= 0) {
      throw const AppException(
        'O total da encomenda tem de ser maior do que zero.',
        code: 'INVALID_AMOUNT',
      );
    }
    // Há um só entregador: a entrega segue logo para ele.
    if (courierId == null) {
      final rows = await database.db.query(
        'users',
        columns: ['id', 'full_name', 'roles_json'],
        where: "status = 'ACTIVE'",
      );
      for (final row in rows) {
        if ((row['roles_json'] as String? ?? '').contains('COURIER')) {
          courierId = row['id'] as String;
          courierName = row['full_name'] as String? ?? '';
          break;
        }
      }
    }
    final now = DateTime.now().toUtc();
    final orderId = _uuid.v4();
    final deliveryId = _uuid.v4();
    final schedule = scheduledAt ?? now.add(const Duration(days: 1));
    final total = await database.count('orders');
    final orderCode = 'ENC-${(total + 1).toString().padLeft(6, '0')}';
    final deliveryCode = 'ENT-${(total + 1).toString().padLeft(6, '0')}';
    final emptyBottles = anonymousClient ? bottlesFull : bottlesEmpty;
    final paymentId = paymentMethod == null ? null : _uuid.v4();
    final paymentDescription = 'Pagamento da encomenda $orderCode';
    final paymentResponsible = responsible.trim().isEmpty
        ? 'Gestão'
        : responsible.trim();

    final order = Order(
      id: orderId,
      code: orderCode,
      clientId: client.id,
      clientName: client.name,
      clientPhone: client.phone,
      status: OrderStatus.nova,
      description: description.trim(),
      bottlesFull: bottlesFull,
      bottlesEmpty: emptyBottles,
      totalAmount: totalAmount,
      notes: notes,
      deliveryId: deliveryId,
      createdAt: now,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );

    final delivery = Delivery(
      id: deliveryId,
      code: deliveryCode,
      orderId: orderId,
      clientId: client.id,
      clientName: client.name,
      clientPhone: client.phone,
      courierName: courierName ?? '',
      courierId: courierId,
      status: DeliveryStatus.agendada,
      scheduledAt: schedule,
      bottlesDelivered: 0,
      bottlesCollected: 0,
      amountCollected: paymentId == null ? 0 : totalAmount,
      notes: null,
      createdAt: now,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );

    await database.db.transaction((txn) async {
      await txn.insert('orders', order.toDbMap());
      await txn.insert('deliveries', delivery.toDbMap());
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.orderCreated,
        aggregateType: 'ORDER',
        aggregateId: orderId,
        payload: {
          'order_id': orderId,
          'code': orderCode,
          'client_id': client.id,
          'status': order.status.code,
          'description': order.description,
          'bottles_full': bottlesFull,
          'bottles_empty': emptyBottles,
          'total_amount': totalAmount,
          'payment_required': anonymousClient,
          if (paymentId != null)
            'payment': {
              'movement_id': paymentId,
              'amount': totalAmount,
              'category': 'Venda de água',
              'description': paymentDescription,
              'payment_method': paymentMethod!.code,
              'responsible': paymentResponsible,
              'occurred_at': now.toIso8601String(),
            },
          'notes': notes,
          'delivery': {
            'delivery_id': deliveryId,
            'code': deliveryCode,
            'scheduled_at': schedule.toIso8601String(),
            if (courierId != null) 'courier_id': courierId,
          },
        },
        occurredAt: now,
      );
      if (paymentId != null) {
        await txn.insert('finance_movements', {
          'id': paymentId,
          'movement_type': MovementType.entrada.code,
          'amount': totalAmount,
          'occurred_at': now.toIso8601String(),
          'category': 'Venda de água',
          'description': paymentDescription,
          'payment_method': paymentMethod!.code,
          'responsible': paymentResponsible,
          'client_id': client.id,
          'order_id': orderId,
          'created_offline': 1,
          'sync_status': 'PENDENTE',
          'created_at': now.toIso8601String(),
        });
      }
    });
    return order;
  }

  /// Corrige a encomenda. A data só muda se a entrega ainda estiver por fazer.
  Future<void> updateLocal(
    Order order, {
    required int bottlesFull,
    required int bottlesEmpty,
    required double totalAmount,
    required String description,
    String? notes,
    DateTime? scheduledAt,
  }) async {
    if (bottlesFull < 1) {
      throw const AppException(
        'Indique pelo menos um garrafão cheio.',
        code: 'INVALID_QUANTITY',
      );
    }
    if (totalAmount < 0) {
      throw const AppException(
        'O valor não pode ser negativo.',
        code: 'INVALID_AMOUNT',
      );
    }
    final now = DateTime.now().toUtc();
    final cleanNotes = notes == null || notes.trim().isEmpty
        ? null
        : notes.trim();
    await database.db.transaction((txn) async {
      await txn.update(
        'orders',
        {
          'bottles_full': bottlesFull,
          'bottles_empty': bottlesEmpty,
          'total_amount': totalAmount,
          'description': description.trim(),
          'notes': cleanNotes,
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [order.id],
      );
      if (scheduledAt != null) {
        await txn.update(
          'deliveries',
          {
            'scheduled_at': scheduledAt.toUtc().toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          where: "order_id = ? AND status IN ('AGENDADA', 'REMARCADA')",
          whereArgs: [order.id],
        );
      }
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.orderUpdated,
        aggregateType: 'ORDER',
        aggregateId: order.id,
        payload: {
          'order_id': order.id,
          'bottles_full': bottlesFull,
          'bottles_empty': bottlesEmpty,
          'total_amount': totalAmount,
          'description': description.trim(),
          'notes': cleanNotes,
          if (scheduledAt != null)
            'scheduled_at': scheduledAt.toUtc().toIso8601String(),
        },
        occurredAt: now,
      );
    });
  }

  /// Apaga a encomenda e a entrega dela. Os pagamentos ficam nas finanças.
  Future<void> deleteLocal(String orderId) async {
    final now = DateTime.now().toUtc();
    await database.db.transaction((txn) async {
      await txn.delete(
        'deliveries',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      await txn.delete('orders', where: 'id = ?', whereArgs: [orderId]);
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.orderDeleted,
        aggregateType: 'ORDER',
        aggregateId: orderId,
        payload: {'order_id': orderId},
        occurredAt: now,
      );
    });
  }

  Future<Order> changeStatus(Order order, OrderStatus newStatus) async {
    if (order.status == OrderStatus.concluida ||
        order.status == OrderStatus.cancelada) {
      throw const AppException(
        'Uma encomenda concluída ou cancelada não pode mudar de estado.',
        code: 'ORDER_LOCKED',
      );
    }
    final now = DateTime.now().toUtc();
    await database.db.transaction((txn) async {
      await txn.update(
        'orders',
        {
          'status': newStatus.code,
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [order.id],
      );
      await outbox.enqueue(
        txn,
        eventType: newStatus == OrderStatus.cancelada
            ? OutboxEvents.orderCancelled
            : OutboxEvents.orderStatusChanged,
        aggregateType: 'ORDER',
        aggregateId: order.id,
        payload: {
          'order_id': order.id,
          'from': order.status.code,
          'to': newStatus.code,
        },
        occurredAt: now,
      );
    });
    return Order(
      id: order.id,
      code: order.code,
      clientId: order.clientId,
      clientName: order.clientName,
      clientPhone: order.clientPhone,
      status: newStatus,
      description: order.description,
      bottlesFull: order.bottlesFull,
      bottlesEmpty: order.bottlesEmpty,
      totalAmount: order.totalAmount,
      notes: order.notes,
      deliveryId: order.deliveryId,
      createdAt: order.createdAt,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );
  }
}
