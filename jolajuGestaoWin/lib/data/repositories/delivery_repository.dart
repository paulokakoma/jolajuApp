import '../../core/errors/app_exception.dart';
import '../local/app_database.dart';
import '../models/delivery.dart';
import '../models/order.dart';
import '../outbox/outbox_service.dart';

class DeliveryRepository {
  DeliveryRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;

  Future<List<Delivery>> list({DeliveryStatus? status, String? courier}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (status != null) {
      where.add('status = ?');
      args.add(status.code);
    }
    if (courier != null && courier.trim().isNotEmpty) {
      where.add('LOWER(courier_name) LIKE ?');
      args.add('%${courier.toLowerCase()}%');
    }
    final rows = await database.db.query(
      'deliveries',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'scheduled_at DESC',
      limit: 200,
    );
    return rows.map(Delivery.fromDbMap).toList();
  }

  Future<List<Delivery>> forClient(String clientId) async {
    final rows = await database.db.query(
      'deliveries',
      where: 'client_id = ?',
      whereArgs: [clientId],
      orderBy: 'scheduled_at DESC',
    );
    return rows.map(Delivery.fromDbMap).toList();
  }

  Future<Delivery?> findById(String id) async {
    final rows = await database.db.query(
      'deliveries',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Delivery.fromDbMap(rows.first);
  }

  Future<int> countOpen() async {
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM deliveries WHERE status IN (?, ?)',
      [DeliveryStatus.agendada.code, DeliveryStatus.emRota.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<Map<DeliveryStatus, int>> countByStatus() async {
    final rows = await database.db.rawQuery(
      'SELECT status, COUNT(*) AS total FROM deliveries GROUP BY status',
    );
    final result = <DeliveryStatus, int>{};
    for (final row in rows) {
      result[DeliveryStatus.fromCode(row['status'] as String?)] =
          (row['total'] as int?) ?? 0;
    }
    return result;
  }

  /// Atribui (ou troca) o entregador. Chega ao Entregador na próxima
  /// sincronização dele, depois de a gestão sincronizar.
  Future<Delivery> assignCourier(
    Delivery delivery, {
    required String courierId,
    required String courierName,
  }) async {
    if (delivery.status == DeliveryStatus.concluida ||
        delivery.status == DeliveryStatus.parcial ||
        delivery.status == DeliveryStatus.cancelada) {
      throw const AppException(
        'Não é possível atribuir uma entrega já fechada.',
        code: 'DELIVERY_LOCKED',
      );
    }
    final now = DateTime.now().toUtc();
    await database.db.transaction((txn) async {
      await txn.update(
        'deliveries',
        {
          'courier_id': courierId,
          'courier_name': courierName,
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [delivery.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.deliveryAssigned,
        aggregateType: 'DELIVERY',
        aggregateId: delivery.id,
        payload: {
          'delivery_id': delivery.id,
          'courier_id': courierId,
          'courier_name': courierName,
        },
        occurredAt: now,
      );
    });
    final rows = await database.db.query(
      'deliveries',
      where: 'id = ?',
      whereArgs: [delivery.id],
      limit: 1,
    );
    return Delivery.fromDbMap(rows.single);
  }

  /// Gestor ou operador marca a entrega como feita: os garrafões da
  /// encomenda contam como entregues e a encomenda fica concluída.
  Future<Delivery> markDelivered(Delivery delivery) async {
    final rows = await database.db.query(
      'orders',
      columns: ['bottles_full'],
      where: 'id = ?',
      whereArgs: [delivery.orderId],
      limit: 1,
    );
    final ordered = rows.isEmpty ? null : rows.first['bottles_full'] as int?;
    return changeStatus(
      delivery,
      DeliveryStatus.concluida,
      bottlesDelivered: delivery.bottlesDelivered > 0
          ? delivery.bottlesDelivered
          : (ordered ?? 1),
    );
  }

  /// Entrega de cada encomenda (a encomenda tem uma só entrega).
  Future<Map<String, Delivery>> byOrder() async {
    final rows = await database.db.query('deliveries');
    return {
      for (final r in rows) (r['order_id'] as String): Delivery.fromDbMap(r),
    };
  }

  Future<Delivery?> forOrder(String orderId) async {
    final rows = await database.db.query(
      'deliveries',
      where: 'order_id = ?',
      whereArgs: [orderId],
      limit: 1,
    );
    return rows.isEmpty ? null : Delivery.fromDbMap(rows.first);
  }

  /// Avança o estado da entrega e mantém a encomenda coerente.
  Future<Delivery> changeStatus(
    Delivery delivery,
    DeliveryStatus newStatus, {
    int? bottlesDelivered,
    int? bottlesCollected,
    double? amountCollected,
    String? notes,
    String? courierName,
    DateTime? rescheduledFor,
  }) async {
    _validateTransition(delivery.status, newStatus);
    final scheduledAt = (rescheduledFor ?? delivery.scheduledAt).toUtc();
    final now = DateTime.now().toUtc();
    final delivered = bottlesDelivered ?? delivery.bottlesDelivered;
    final collected = bottlesCollected ?? delivery.bottlesCollected;
    final amount = amountCollected ?? delivery.amountCollected;
    final courier = courierName ?? delivery.courierName;

    await database.db.transaction((txn) async {
      await txn.update(
        'deliveries',
        {
          'status': newStatus.code,
          'completed_at': newStatus == DeliveryStatus.concluida
              ? now.toIso8601String()
              : delivery.completedAt?.toIso8601String(),
          'bottles_delivered': delivered,
          'bottles_collected': collected,
          'amount_collected': amount,
          'courier_name': courier,
          'scheduled_at': scheduledAt.toIso8601String(),
          'notes': notes ?? delivery.notes,
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [delivery.id],
      );

      final eventType = switch (newStatus) {
        DeliveryStatus.emRota => OutboxEvents.deliveryStarted,
        DeliveryStatus.concluida => OutboxEvents.deliveryCompleted,
        DeliveryStatus.falhada => OutboxEvents.deliveryFailed,
        DeliveryStatus.remarcada => OutboxEvents.deliveryRescheduled,
        DeliveryStatus.agendada => OutboxEvents.deliveryCreated,
        // Bloqueados em _validateTransition: só chegam pelo servidor.
        DeliveryStatus.parcial ||
        DeliveryStatus.cancelada => throw const AppException(
          'Este estado só pode ser definido no servidor.',
          code: 'INVALID_TRANSITION',
        ),
      };

      await outbox.enqueue(
        txn,
        eventType: eventType,
        aggregateType: 'DELIVERY',
        aggregateId: delivery.id,
        payload: {
          'delivery_id': delivery.id,
          'order_id': delivery.orderId,
          'client_id': delivery.clientId,
          'from': delivery.status.code,
          'to': newStatus.code,
          'courier_name': courier,
          'bottles_delivered': delivered,
          'bottles_collected': collected,
          'amount_collected': amount,
          'notes': notes,
          if (rescheduledFor != null) ...{
            'rescheduled_for': scheduledAt.toIso8601String(),
            'reason': notes,
          },
          'occurred_at': now.toIso8601String(),
        },
        occurredAt: now,
      );

      if (newStatus == DeliveryStatus.concluida) {
        await txn.update(
          'orders',
          {
            'status': OrderStatus.concluida.code,
            'updated_at': now.toIso8601String(),
            'sync_status': 'PENDENTE',
          },
          where: 'id = ?',
          whereArgs: [delivery.orderId],
        );
      }
    });

    return Delivery(
      id: delivery.id,
      code: delivery.code,
      orderId: delivery.orderId,
      clientId: delivery.clientId,
      clientName: delivery.clientName,
      clientPhone: delivery.clientPhone,
      courierName: courier,
      courierId: delivery.courierId,
      status: newStatus,
      scheduledAt: scheduledAt,
      completedAt: newStatus == DeliveryStatus.concluida
          ? now
          : delivery.completedAt,
      bottlesDelivered: delivered,
      bottlesCollected: collected,
      amountCollected: amount,
      notes: notes ?? delivery.notes,
      createdAt: delivery.createdAt,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );
  }

  void _validateTransition(DeliveryStatus from, DeliveryStatus to) {
    if (from == to) {
      throw const AppException(
        'A entrega já se encontra neste estado.',
        code: 'SAME_STATUS',
      );
    }
    if (from == DeliveryStatus.concluida ||
        from == DeliveryStatus.parcial ||
        from == DeliveryStatus.cancelada) {
      throw const AppException(
        'Uma entrega fechada só pode ser corrigida por estorno auditado.',
        code: 'DELIVERY_LOCKED',
      );
    }
    if (to == DeliveryStatus.parcial || to == DeliveryStatus.cancelada) {
      throw const AppException(
        'Este estado só pode ser definido no servidor.',
        code: 'INVALID_TRANSITION',
      );
    }
    // Concluir é possível a partir de qualquer estado em aberto.
    if (to == DeliveryStatus.concluida || to == DeliveryStatus.remarcada) {
      return;
    }
    if (from == DeliveryStatus.agendada && to != DeliveryStatus.emRota) {
      throw const AppException(
        'Uma entrega agendada tem de passar primeiro a "Em rota".',
        code: 'INVALID_TRANSITION',
      );
    }
    if (from == DeliveryStatus.emRota &&
        to != DeliveryStatus.concluida &&
        to != DeliveryStatus.falhada) {
      throw const AppException(
        'Uma entrega em rota só pode ser concluída ou falhada.',
        code: 'INVALID_TRANSITION',
      );
    }
    if ((from == DeliveryStatus.falhada || from == DeliveryStatus.remarcada) &&
        to != DeliveryStatus.remarcada &&
        to != DeliveryStatus.agendada) {
      throw const AppException(
        'Uma entrega falhada só pode ser remarcada.',
        code: 'INVALID_TRANSITION',
      );
    }
  }
}
