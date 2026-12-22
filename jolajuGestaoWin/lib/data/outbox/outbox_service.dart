import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/state/local_data_revision.dart';
import '../local/app_database.dart';
import '../models/outbox_entry.dart';

class OutboxEvents {
  OutboxEvents._();

  static const String clientCreated = 'CLIENT_CREATED';
  static const String clientStatusChanged = 'CLIENT_STATUS_CHANGED';
  static const String clientUpdated = 'CLIENT_UPDATED';
  static const String clientDeleted = 'CLIENT_DELETED';
  static const String orderCreated = 'ORDER_CREATED';
  static const String orderStatusChanged = 'ORDER_STATUS_CHANGED';
  static const String orderCancelled = 'ORDER_CANCELLED';
  static const String orderUpdated = 'ORDER_UPDATED';
  static const String orderDeleted = 'ORDER_DELETED';
  static const String deliveryCreated = 'DELIVERY_CREATED';
  static const String deliveryStarted = 'DELIVERY_STARTED';
  static const String deliveryCompleted = 'DELIVERY_COMPLETED';
  static const String deliveryFailed = 'DELIVERY_FAILED';
  static const String deliveryRescheduled = 'DELIVERY_RESCHEDULED';
  static const String deliveryAssigned = 'DELIVERY_ASSIGNED';
  static const String bottleMovement = 'BOTTLE_MOVEMENT_RECORDED';
  static const String financeMovement = 'FINANCE_MOVEMENT_RECORDED';
  static const String payableCreated = 'PAYABLE_CREATED';
  static const String payablePaid = 'PAYABLE_PAID';
  static const String financeMovementUpdated = 'FINANCE_MOVEMENT_UPDATED';
  static const String financeMovementDeleted = 'FINANCE_MOVEMENT_DELETED';
  static const String financeCategoryDeleted = 'FINANCE_CATEGORY_DELETED';
  static const String payableUpdated = 'PAYABLE_UPDATED';
  static const String payableDeleted = 'PAYABLE_DELETED';
  static const String smsQueued = 'SMS_QUEUED';
}

/// Identidade usada no envelope de cada evento.
class OutboxActor {
  String actorId = 'local';
  String actorRole = 'LOCAL';
  String deviceId = 'unknown';

  void update({
    required String actorId,
    required String actorRole,
    required String deviceId,
  }) {
    this.actorId = actorId;
    this.actorRole = actorRole;
    this.deviceId = deviceId;
  }
}

/// Fila local de operações (outbox transacional).
///
/// O evento é escrito na mesma transação SQLite da alteração de negócio. A UI
/// distingue "guardado localmente" de "aceite pelo servidor".
class OutboxService {
  OutboxService({
    required this.database,
    OutboxActor? actor,
    this.localRevision,
  }) : actor = actor ?? OutboxActor();

  final AppDatabase database;
  final OutboxActor actor;
  final LocalDataRevision? localRevision;
  final Uuid _uuid = const Uuid();

  static const String _table = 'outbox';

  /// Insere um evento na outbox. Deve ser chamado dentro de `db.transaction`.
  Future<OutboxEntry> enqueue(
    DatabaseExecutor executor, {
    required String eventType,
    required String aggregateType,
    required String aggregateId,
    required Map<String, dynamic> payload,
    DateTime? occurredAt,
    String? correlationId,
    String? causationId,
  }) async {
    final eventId = _uuid.v4();
    final now = (occurredAt ?? DateTime.now().toUtc()).toUtc();
    final envelope = <String, dynamic>{
      'event_id': eventId,
      'event_type': eventType,
      'schema_version': 1,
      'occurred_at': now.toIso8601String(),
      'actor_id': actor.actorId,
      'actor_role': actor.actorRole,
      'device_id': actor.deviceId,
      'app_version': AppConfig.appVersion,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      'correlation_id': correlationId ?? _uuid.v4(),
      if (causationId != null) 'causation_id': causationId,
      'idempotency_key': eventId,
      'payload': payload,
    };

    final localSequence = await executor.insert(_table, {
      'event_id': eventId,
      'event_type': eventType,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      'payload': jsonEncode(envelope),
      'status': OutboxStatus.pendente.code,
      'attempts': 0,
      'last_error': null,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });

    // Avisa a interface no mesmo instante da escrita local: as outras abas
    // recarregam da base local sem esperar pelo servidor.
    localRevision?.changed();

    return OutboxEntry(
      localSequence: localSequence,
      eventId: eventId,
      eventType: eventType,
      aggregateType: aggregateType,
      aggregateId: aggregateId,
      payload: envelope,
      status: OutboxStatus.pendente,
      attempts: 0,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<List<OutboxEntry>> pending({
    int limit = AppConfig.outboxBatchSize,
  }) async {
    final rows = await database.db.query(
      _table,
      where: 'status = ?',
      whereArgs: [OutboxStatus.pendente.code],
      orderBy: 'local_sequence ASC',
      limit: limit,
    );
    return rows.map(OutboxEntry.fromDbMap).toList();
  }

  Future<List<OutboxEntry>> all({int limit = 100}) async {
    final rows = await database.db.query(
      _table,
      orderBy: 'local_sequence DESC',
      limit: limit,
    );
    return rows.map(OutboxEntry.fromDbMap).toList();
  }

  Future<int> pendingCount() async {
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM $_table WHERE status = ?',
      [OutboxStatus.pendente.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<int> attentionCount() async {
    final result = await database.db.rawQuery(
      // Recusados são definitivos (vêem-se no ecrã de sincronização): não
      // deixam o estado "com atenção" para sempre.
      'SELECT COUNT(*) AS total FROM $_table WHERE status IN (?, ?)',
      [OutboxStatus.conflito.code, OutboxStatus.enviado.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<void> markSent(List<OutboxEntry> entries) async {
    if (entries.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    final batch = database.db.batch();
    for (final entry in entries) {
      batch.update(
        _table,
        {
          'status': OutboxStatus.enviado.code,
          'attempts': entry.attempts + 1,
          'updated_at': now,
        },
        where: 'local_sequence = ?',
        whereArgs: [entry.localSequence],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> applyResult(
    OutboxEntry entry,
    String result, {
    String? message,
  }) async {
    final status = switch (result.toUpperCase()) {
      'ACCEPTED' => OutboxStatus.aceite,
      'DUPLICATE' => OutboxStatus.duplicado,
      'REJECTED' => OutboxStatus.rejeitado,
      'CONFLICT' => OutboxStatus.conflito,
      _ => OutboxStatus.pendente,
    };
    await database.db.update(
      _table,
      {
        'status': status.code,
        'last_error': message,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'local_sequence = ?',
      whereArgs: [entry.localSequence],
    );
  }

  Future<void> recordFailure(OutboxEntry entry, String error) async {
    await database.db.update(
      _table,
      {
        'status': OutboxStatus.pendente.code,
        'attempts': entry.attempts + 1,
        'last_error': error,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'local_sequence = ?',
      whereArgs: [entry.localSequence],
    );
  }

  /// Repõe eventos que ficaram "enviados" porque o processo parou entre
  /// marcar o envio e receber a resposta. O servidor deduplica por `event_id`,
  /// por isso reenviar é seguro e não cria registos duplicados.
  Future<int> requeueStaleSent({
    Duration maxAge = const Duration(minutes: 5),
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final cutoff = DateTime.now().toUtc().subtract(maxAge).toIso8601String();
    return database.db.update(
      _table,
      {
        'status': OutboxStatus.pendente.code,
        'last_error': 'Envio interrompido; a reenviar.',
        'updated_at': now,
      },
      where: 'status = ? AND updated_at < ?',
      whereArgs: [OutboxStatus.enviado.code, cutoff],
    );
  }

  /// Repõe na fila eventos rejeitados ou em conflito, após revisão.
  Future<int> retryFailed() async {
    await requeueStaleSent();
    return database.db.update(
      _table,
      {
        'status': OutboxStatus.pendente.code,
        'last_error': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'status IN (?, ?)',
      whereArgs: [OutboxStatus.rejeitado.code, OutboxStatus.conflito.code],
    );
  }

  Future<void> clear() async {
    await database.db.delete(_table);
  }

  Future<String?> getState(String key) async {
    final rows = await database.db.query(
      'sync_state',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setState(String key, String value) async {
    await database.db.insert('sync_state', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
