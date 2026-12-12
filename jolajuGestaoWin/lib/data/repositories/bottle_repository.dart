import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../local/app_database.dart';
import '../models/bottle.dart';
import '../outbox/outbox_service.dart';

class BottleRepository {
  BottleRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  final Uuid _uuid = const Uuid();

  Future<List<BottleBalance>> balances({HolderType? holderType}) async {
    final rows = await database.db.query(
      'bottle_balances',
      where: holderType == null ? null : 'holder_type = ?',
      whereArgs: holderType == null ? null : [holderType.code],
      orderBy: 'holder_type ASC, holder_name ASC',
    );
    return rows.map(BottleBalance.fromDbMap).toList();
  }

  /// Substitui os saldos locais pelos do servidor (`GET /bottles/balances`).
  /// O servidor conta garrafões individuais; aqui agregam-se por detentor.
  Future<void> replaceBalancesFromServer(
    List<Map<String, dynamic>> rows,
  ) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final grouped = <String, Map<String, Object?>>{};
    for (final row in rows) {
      final type = row['holderType']?.toString();
      if (type == null || type == 'NENHUM') continue;
      final holderId = row['holderId']?.toString() ?? type;
      final key = '$type:$holderId';
      final entry = grouped.putIfAbsent(
        key,
        () => {
          'id': key,
          'holder_type': type,
          'holder_id': holderId,
          'full_count': 0,
          'empty_count': 0,
          'damaged_count': 0,
          'updated_at': now,
        },
      );
      final quantity = (row['quantity'] as num?)?.toInt() ?? 0;
      final column = switch (row['physicalState']?.toString()) {
        'CHEIO' => 'full_count',
        'VAZIO' => 'empty_count',
        'DANIFICADO' => 'damaged_count',
        _ => null,
      };
      if (column != null) entry[column] = (entry[column] as int) + quantity;
    }

    await database.db.transaction((txn) async {
      Future<String> nameOf(String type, String id) async {
        final (table, column) = switch (type) {
          'ENTREGADOR' => ('users', 'full_name'),
          'CLIENTE' => ('clients', 'name'),
          _ => ('', ''),
        };
        if (table.isEmpty) return HolderType.fromCode(type).label;
        final found = await txn.query(
          table,
          columns: [column],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        return found.isEmpty
            ? '${HolderType.fromCode(type).label} ${id.substring(0, id.length < 8 ? id.length : 8)}'
            : found.first[column] as String;
      }

      await txn.delete('bottle_balances');
      for (final entry in grouped.values) {
        entry['holder_name'] = await nameOf(
          entry['holder_type'] as String,
          entry['holder_id'] as String,
        );
        await txn.insert('bottle_balances', entry);
      }
    });
  }

  Future<List<BottleMovement>> movements({int limit = 200}) async {
    final rows = await database.db.query(
      'bottle_movements',
      orderBy: 'occurred_at DESC',
      limit: limit,
    );
    return rows.map(BottleMovement.fromDbMap).toList();
  }

  Future<BottleTotals> totals() async {
    final rows = await database.db.rawQuery('''
      SELECT
        COALESCE(SUM(full_count), 0) AS full,
        COALESCE(SUM(empty_count), 0) AS empty,
        COALESCE(SUM(damaged_count), 0) AS damaged
      FROM bottle_balances
    ''');
    final row = rows.first;
    final full = (row['full'] as num?)?.toInt() ?? 0;
    final empty = (row['empty'] as num?)?.toInt() ?? 0;
    final damaged = (row['damaged'] as int?) ?? 0;
    return BottleTotals(full: full, empty: empty, damaged: damaged);
  }

  Future<BottleTotals> totalsFor(HolderType type) async {
    final rows = await database.db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(full_count), 0) AS full,
        COALESCE(SUM(empty_count), 0) AS empty,
        COALESCE(SUM(damaged_count), 0) AS damaged
      FROM bottle_balances
      WHERE holder_type = ?
    ''',
      [type.code],
    );
    final row = rows.first;
    return BottleTotals(
      full: (row['full'] as num?)?.toInt() ?? 0,
      empty: (row['empty'] as num?)?.toInt() ?? 0,
      damaged: (row['damaged'] as num?)?.toInt() ?? 0,
    );
  }

  Future<BottleMovement> registerMovement({
    required BottleBalance from,
    required BottleBalance to,
    required BottleState state,
    required int quantity,
    String? bottleCode,
    String? notes,
  }) async {
    if (quantity < 1) {
      throw const AppException(
        'Indique uma quantidade válida.',
        code: 'INVALID_QUANTITY',
      );
    }
    if (from.id == to.id) {
      throw const AppException(
        'A origem e o destino têm de ser diferentes.',
        code: 'SAME_HOLDER',
      );
    }
    final available = switch (state) {
      BottleState.cheio => from.fullCount,
      BottleState.vazio => from.emptyCount,
      BottleState.danificado => from.damagedCount,
    };
    if (available < quantity) {
      throw AppException(
        'O detentor de origem só tem $available garrafão(ões) '
        '${state.label.toLowerCase()}(s).',
        code: 'INSUFFICIENT_BOTTLES',
      );
    }

    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final movement = BottleMovement(
      id: id,
      bottleCode: bottleCode,
      quantity: quantity,
      state: state,
      fromHolderType: from.holderType,
      fromHolderName: from.holderName,
      toHolderType: to.holderType,
      toHolderName: to.holderName,
      occurredAt: now,
      notes: notes,
      syncStatus: 'PENDENTE',
    );

    await database.db.transaction((txn) async {
      await _applyDelta(txn, from, state, -quantity, now);
      await _applyDelta(txn, to, state, quantity, now);
      await txn.insert('bottle_movements', movement.toDbMap());
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.bottleMovement,
        aggregateType: 'BOTTLE',
        aggregateId: id,
        payload: {
          'movement_id': id,
          'bottle_code': bottleCode,
          'quantity': quantity,
          'state': state.code,
          'from_holder_type': from.holderType.code,
          'from_holder_id': from.holderId,
          'from_holder_name': from.holderName,
          'to_holder_type': to.holderType.code,
          'to_holder_id': to.holderId,
          'to_holder_name': to.holderName,
          'occurred_at': now.toIso8601String(),
          'notes': notes,
        },
        occurredAt: now,
      );
    });
    return movement;
  }

  Future<void> _applyDelta(
    DatabaseExecutor txn,
    BottleBalance balance,
    BottleState state,
    int delta,
    DateTime now,
  ) async {
    final column = switch (state) {
      BottleState.cheio => 'full_count',
      BottleState.vazio => 'empty_count',
      BottleState.danificado => 'damaged_count',
    };
    final current = switch (state) {
      BottleState.cheio => balance.fullCount,
      BottleState.vazio => balance.emptyCount,
      BottleState.danificado => balance.damagedCount,
    };
    final next = (current + delta).clamp(0, 1 << 30);
    await txn.update(
      'bottle_balances',
      {column: next, 'updated_at': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [balance.id],
    );
  }

  /// Saldo por cliente usado na ficha do cliente.
  Future<BottleBalance?> balanceForClient(String clientId) async {
    final rows = await database.db.query(
      'bottle_balances',
      where: 'holder_type = ? AND holder_id = ?',
      whereArgs: [HolderType.cliente.code, clientId],
      limit: 1,
    );
    return rows.isEmpty ? null : BottleBalance.fromDbMap(rows.first);
  }
}

class BottleTotals {
  const BottleTotals({
    required this.full,
    required this.empty,
    required this.damaged,
  });

  final int full;
  final int empty;
  final int damaged;

  int get total => full + empty + damaged;
}
