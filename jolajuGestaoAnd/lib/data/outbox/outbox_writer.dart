import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';

/// Constrói e grava eventos na outbox. Os repositórios chamam [enqueue] com a
/// mesma transação que grava a projeção local.
class OutboxWriter {
  OutboxWriter({
    required this.deviceId,
    required this.actorId,
    required this.actorRole,
    this.appVersion = AppConfig.appVersion,
  });

  final String deviceId;
  final String Function() actorId;
  final String Function() actorRole;
  final String appVersion;
  final Uuid _uuid = const Uuid();

  Future<String> enqueue(
    DatabaseExecutor db, {
    required String eventType,
    required String aggregateType,
    required String aggregateId,
    required Map<String, Object?> payload,
    DateTime? occurredAt,
    String? correlationId,
    String? causationId,
    String? idempotencyKey,
  }) async {
    final eventId = _uuid.v4();
    final occurred = (occurredAt ?? DateTime.now()).toUtc();
    final key = idempotencyKey ?? eventId;
    final envelope = <String, Object?>{
      'event_id': eventId,
      'event_type': eventType,
      'schema_version': 1,
      'occurred_at': occurred.toIso8601String(),
      'actor_id': actorId(),
      'actor_role': actorRole(),
      'device_id': deviceId,
      'app_version': appVersion,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      if (correlationId != null) 'correlation_id': correlationId,
      if (causationId != null) 'causation_id': causationId,
      'idempotency_key': key,
      'payload': payload,
    };
    final now = DateTime.now().toUtc().toIso8601String();

    await db.insert('outbox', {
      'event_id': eventId,
      'event_type': eventType,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      'payload': jsonEncode(envelope),
      'status': 'PENDENTE',
      'attempts': 0,
      'created_at': now,
      'updated_at': now,
    });
    return eventId;
  }
}
