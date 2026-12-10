import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../models/outbox_entry.dart';

class OutboxRepository {
  OutboxRepository(this._db);

  final Database _db;

  Future<int> pendingCount() async {
    final result = await _db.rawQuery(
      "SELECT COUNT(*) AS total FROM outbox WHERE status IN ('PENDENTE','ENVIADO')",
    );
    return _asInt(result.first['total']);
  }

  Future<int> problemCount() async {
    final result = await _db.rawQuery(
      "SELECT COUNT(*) AS total FROM outbox WHERE status IN ('REJEITADO','CONFLITO')",
    );
    return _asInt(result.first['total']);
  }

  Future<Map<OutboxStatus, int>> countByStatus() async {
    final rows = await _db.rawQuery(
      'SELECT status, COUNT(*) AS total FROM outbox GROUP BY status',
    );
    final counts = <OutboxStatus, int>{};
    for (final row in rows) {
      counts[OutboxStatus.fromDb(row['status']?.toString())] =
          _asInt(row['total']);
    }
    return counts;
  }

  Future<List<OutboxEntry>> pending({int limit = 50}) async {
    final rows = await _db.query(
      'outbox',
      where: "status IN ('PENDENTE','ENVIADO')",
      orderBy: 'local_sequence ASC',
      limit: math.max(1, limit),
    );
    return rows.map(OutboxEntry.fromDbMap).toList();
  }

  Future<List<OutboxEntry>> recent({int limit = 20}) async {
    final rows = await _db.query(
      'outbox',
      orderBy: 'local_sequence DESC',
      limit: math.max(1, limit),
    );
    return rows.map(OutboxEntry.fromDbMap).toList();
  }

  Future<void> markSent(List<OutboxEntry> entries) async {
    if (entries.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.transaction((txn) async {
      for (final entry in entries) {
        await txn.update(
          'outbox',
          {
            'status': OutboxStatus.sent.dbValue,
            'attempts': entry.attempts + 1,
            'last_error': null,
            'updated_at': now,
          },
          where: 'event_id = ?',
          whereArgs: [entry.eventId],
        );
      }
    });
  }

  /// Aplica os resultados devolvidos por `/sync/push`. Eventos sem resultado
  /// voltam a `PENDENTE` para nova tentativa, sem perder o trabalho local.
  Future<void> applyResults(
    List<OutboxPushResult> results, {
    required List<OutboxEntry> sentEntries,
    String? missingResultError,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final byId = <String, OutboxPushResult>{
      for (final result in results) result.eventId: result,
    };
    await _db.transaction((txn) async {
      for (final entry in sentEntries) {
        final result = byId[entry.eventId];
        if (result == null) {
          await txn.update(
            'outbox',
            {
              'status': OutboxStatus.pending.dbValue,
              'updated_at': now,
              'last_error': missingResultError ??
                  'O servidor não devolveu resultado para este evento.',
            },
            where: 'event_id = ?',
            whereArgs: [entry.eventId],
          );
          continue;
        }

        final status = result.status == OutboxStatus.pending
            ? OutboxStatus.pending
            : result.status;
        await txn.update(
          'outbox',
          {
            'status': status.dbValue,
            'updated_at': now,
            'last_error': result.message,
            'server_sequence': result.serverSequence,
          },
          where: 'event_id = ?',
          whereArgs: [entry.eventId],
        );
      }

    });
  }

  Future<void> markAllFailed(String message) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.update(
      'outbox',
      {
        'status': OutboxStatus.pending.dbValue,
        'last_error': message,
        'updated_at': now,
      },
      where: "status = 'ENVIADO'",
    );
  }

  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
