import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/formats.dart';
import '../local/app_database.dart';
import '../models/finance.dart';
import '../outbox/outbox_service.dart';

class FinanceSummary {
  const FinanceSummary({required this.income, required this.expense});

  final double income;
  final double expense;

  double get balance => income - expense;
}

class FinanceRepository {
  FinanceRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  final Uuid _uuid = const Uuid();

  Future<List<FinanceMovement>> movements({
    MovementType? type,
    DateTime? from,
    DateTime? to,
    int limit = 200,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (type != null) {
      where.add('movement_type = ?');
      args.add(type.code);
    }
    if (from != null) {
      where.add('occurred_at >= ?');
      args.add(from.toUtc().toIso8601String());
    }
    if (to != null) {
      where.add('occurred_at <= ?');
      args.add(to.toUtc().toIso8601String());
    }
    final rows = await database.db.query(
      'finance_movements',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'occurred_at DESC',
      limit: limit,
    );
    return rows.map(FinanceMovement.fromDbMap).toList();
  }

  Future<FinanceSummary> summary({DateTime? from, DateTime? to}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('occurred_at >= ?');
      args.add(from.toUtc().toIso8601String());
    }
    if (to != null) {
      where.add('occurred_at <= ?');
      args.add(to.toUtc().toIso8601String());
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await database.db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN movement_type = 'ENTRADA' THEN amount ELSE 0 END), 0) AS income,
        COALESCE(SUM(CASE WHEN movement_type = 'SAIDA' THEN amount ELSE 0 END), 0) AS expense
      FROM finance_movements
      $clause
    ''', args);
    final row = rows.first;
    return FinanceSummary(
      income: (row['income'] as num?)?.toDouble() ?? 0,
      expense: (row['expense'] as num?)?.toDouble() ?? 0,
    );
  }

  Future<FinanceSummary> monthSummary() async {
    final now = DateTime.now().toUtc();
    final start = DateTime.utc(now.year, now.month);
    return summary(from: start);
  }

  Future<FinanceMovement> addMovement({
    required MovementType type,
    required double amount,
    required String category,
    required String description,
    required PaymentMethod paymentMethod,
    required String responsible,
    String? reference,
    String? clientId,
    String? orderId,
    String? notes,
    DateTime? occurredAt,
    bool createdOffline = true,
  }) async {
    if (amount <= 0) {
      throw const AppException(
        'O valor tem de ser maior do que zero.',
        code: 'INVALID_AMOUNT',
      );
    }
    if (description.trim().isEmpty) {
      throw const AppException(
        'Indique uma descrição.',
        code: 'DESCRIPTION_REQUIRED',
      );
    }
    final now = DateTime.now().toUtc();
    final movement = FinanceMovement(
      id: _uuid.v4(),
      type: type,
      amount: amount,
      occurredAt: (occurredAt ?? now).toUtc(),
      category: category,
      description: description.trim(),
      paymentMethod: paymentMethod,
      reference: _nullIfEmpty(reference),
      responsible: responsible,
      clientId: clientId,
      orderId: orderId,
      notes: _nullIfEmpty(notes),
      createdOffline: createdOffline,
      syncStatus: 'PENDENTE',
      createdAt: now,
    );

    await database.db.transaction((txn) async {
      await txn.insert('finance_movements', movement.toDbMap());
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.financeMovement,
        aggregateType: 'FINANCE_MOVEMENT',
        aggregateId: movement.id,
        payload: {
          'movement_id': movement.id,
          'movement_type': movement.type.code,
          'amount': movement.amount,
          'occurred_at': movement.occurredAt.toIso8601String(),
          'category': movement.category,
          'description': movement.description,
          'payment_method': movement.paymentMethod.code,
          'reference': movement.reference,
          'responsible': movement.responsible,
          'client_id': movement.clientId,
          'order_id': movement.orderId,
          'notes': movement.notes,
          'created_offline': movement.createdOffline,
        },
        occurredAt: movement.occurredAt,
      );
    });
    return movement;
  }

  /// Corrige um movimento (valor, data, categoria, descrição, método, referência).
  Future<void> updateMovement(
    FinanceMovement movement, {
    required double amount,
    required String category,
    required String description,
    required PaymentMethod paymentMethod,
    required DateTime occurredAt,
    String? reference,
  }) async {
    if (amount <= 0) {
      throw const AppException(
        'O valor tem de ser maior do que zero.',
        code: 'INVALID_AMOUNT',
      );
    }
    if (description.trim().isEmpty) {
      throw const AppException(
        'Indique uma descrição.',
        code: 'DESCRIPTION_REQUIRED',
      );
    }
    final now = DateTime.now().toUtc();
    final values = {
      'amount': amount,
      'category': category.trim(),
      'description': description.trim(),
      'payment_method': paymentMethod.code,
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'reference': _nullIfEmpty(reference),
    };
    await database.db.transaction((txn) async {
      await txn.update(
        'finance_movements',
        {...values, 'sync_status': 'PENDENTE'},
        where: 'id = ?',
        whereArgs: [movement.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.financeMovementUpdated,
        aggregateType: 'FINANCE_MOVEMENT',
        aggregateId: movement.id,
        payload: {'movement_id': movement.id, ...values},
        occurredAt: now,
      );
    });
  }

  Future<void> deleteMovement(FinanceMovement movement) async {
    await database.db.transaction((txn) async {
      await txn.delete(
        'finance_movements',
        where: 'id = ?',
        whereArgs: [movement.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.financeMovementDeleted,
        aggregateType: 'FINANCE_MOVEMENT',
        aggregateId: movement.id,
        payload: {'movement_id': movement.id},
        occurredAt: DateTime.now().toUtc(),
      );
    });
  }

  /// Corrige nome, beneficiário, valor, vencimento e notas da conta a pagar.
  Future<void> updatePayable(
    Payable payable, {
    required String name,
    required String payee,
    required double estimatedAmount,
    required DateTime dueDate,
    String? notes,
  }) async {
    if (name.trim().isEmpty || payee.trim().isEmpty) {
      throw const AppException(
        'Indique o nome e o beneficiário da conta.',
        code: 'NAME_REQUIRED',
      );
    }
    if (estimatedAmount <= 0) {
      throw const AppException(
        'O valor previsto tem de ser positivo.',
        code: 'INVALID_AMOUNT',
      );
    }
    final payableId = payable.templateId ?? payable.id;
    final keepAlert = payable.dueDate.difference(payable.alertDate);
    final due = dueDate.toUtc();
    await database.db.transaction((txn) async {
      await txn.update(
        'payables',
        {
          'name': name.trim(),
          'payee': payee.trim(),
          'notes': _nullIfEmpty(notes),
        },
        where: 'id = ? OR payable_id = ?',
        whereArgs: [payableId, payableId],
      );
      await txn.update(
        'payables',
        {
          'estimated_amount': estimatedAmount,
          'due_date': due.toIso8601String(),
          'alert_date': due.subtract(keepAlert).toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [payable.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.payableUpdated,
        aggregateType: 'PAYABLE',
        aggregateId: payableId,
        payload: {
          'payable_id': payableId,
          if (payable.templateId != null) 'occurrence_id': payable.id,
          'name': name.trim(),
          'payee': payee.trim(),
          'estimated_amount': estimatedAmount,
          'due_date': due.toIso8601String(),
          'notes': _nullIfEmpty(notes),
        },
        occurredAt: DateTime.now().toUtc(),
      );
    });
  }

  /// Apaga a conta e todas as ocorrências. Os pagamentos ficam nos movimentos.
  Future<void> deletePayable(Payable payable) async {
    final payableId = payable.templateId ?? payable.id;
    await database.db.transaction((txn) async {
      await txn.delete(
        'payables',
        where: 'id = ? OR payable_id = ?',
        whereArgs: [payableId, payableId],
      );
      await txn.delete(
        'remote_payables',
        where: 'id = ?',
        whereArgs: [payableId],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.payableDeleted,
        aggregateType: 'PAYABLE',
        aggregateId: payableId,
        payload: {'payable_id': payableId},
        occurredAt: DateTime.now().toUtc(),
      );
    });
  }

  Future<List<Payable>> payables({bool onlyOpen = false}) async {
    final rows = await database.db.query(
      'payables',
      where: onlyOpen ? 'status NOT IN (?, ?)' : null,
      whereArgs: onlyOpen
          ? [PayableStatus.paga.code, PayableStatus.cancelada.code]
          : null,
      orderBy: 'due_date ASC',
    );
    return rows.map(Payable.fromDbMap).toList();
  }

  Future<int> overdueCount() async {
    final now = DateTime.now().toUtc().toIso8601String();
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM payables '
      'WHERE due_date < ? AND status NOT IN (?, ?)',
      [now, PayableStatus.paga.code, PayableStatus.cancelada.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<double> pendingTotal() async {
    final result = await database.db.rawQuery(
      'SELECT COALESCE(SUM(estimated_amount - paid_amount), 0) AS total '
      'FROM payables WHERE status NOT IN (?, ?)',
      [PayableStatus.paga.code, PayableStatus.cancelada.code],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0;
  }

  Future<double> dueSoonTotal({int days = 7}) async {
    final now = DateTime.now().toUtc();
    final end = now.add(Duration(days: days));
    final result = await database.db.rawQuery(
      'SELECT COALESCE(SUM(estimated_amount - paid_amount), 0) AS total '
      'FROM payables WHERE due_date >= ? AND due_date <= ? '
      'AND status NOT IN (?, ?)',
      [
        now.toIso8601String(),
        end.toIso8601String(),
        PayableStatus.paga.code,
        PayableStatus.cancelada.code,
      ],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0;
  }

  Future<Payable> createPayable({
    required String name,
    required String payee,
    required String category,
    required PayableType payableType,
    required double estimatedAmount,
    required DateTime dueDate,
    DateTime? alertDate,
    String recurrence = 'NENHUMA',
    String? notes,
  }) async {
    if (name.trim().isEmpty || payee.trim().isEmpty) {
      throw const AppException(
        'Indique o nome e o beneficiário da conta.',
        code: 'NAME_REQUIRED',
      );
    }
    if (estimatedAmount <= 0) {
      throw const AppException(
        'O valor previsto tem de ser positivo.',
        code: 'INVALID_AMOUNT',
      );
    }
    final now = DateTime.now().toUtc();
    final payable = Payable(
      id: _uuid.v4(),
      name: name.trim(),
      payee: payee.trim(),
      category: category,
      payableType: payableType,
      estimatedAmount: estimatedAmount,
      dueDate: dueDate.toUtc(),
      alertDate: (alertDate ?? dueDate.subtract(const Duration(days: 3)))
          .toUtc(),
      status: PayableStatus.pendente,
      paidAmount: 0,
      recurrence: recurrence,
      notes: _nullIfEmpty(notes),
      createdAt: now,
      syncStatus: 'PENDENTE',
    );

    await database.db.transaction((txn) async {
      await txn.insert('payables', payable.toDbMap());
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.payableCreated,
        aggregateType: 'PAYABLE',
        aggregateId: payable.id,
        payload: {
          'payable_id': payable.id,
          'name': payable.name,
          'payee': payable.payee,
          'category': payable.category,
          'payable_type': payable.payableType.code,
          'estimated_amount': payable.estimatedAmount,
          'due_date': payable.dueDate.toIso8601String(),
          'alert_date': payable.alertDate.toIso8601String(),
          'recurrence': payable.recurrence,
          'notes': payable.notes,
        },
        occurredAt: now,
      );
    });
    return payable;
  }

  /// Paga (total ou parcialmente) uma conta a pagar e gera uma saída efetiva.
  Future<FinanceMovement> payPayable({
    required Payable payable,
    required double amount,
    required PaymentMethod paymentMethod,
    required String responsible,
    String? reference,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw const AppException(
        'O valor pago tem de ser positivo.',
        code: 'INVALID_AMOUNT',
      );
    }
    final outstanding = payable.outstanding;
    if (amount > outstanding + 0.01) {
      throw AppException(
        'O valor excede o saldo em falta (${Formats.money(outstanding)}).',
        code: 'AMOUNT_EXCEEDS_OUTSTANDING',
      );
    }
    final now = DateTime.now().toUtc();
    final newPaid = payable.paidAmount + amount;
    final fullyPaid = newPaid >= payable.estimatedAmount - 0.01;
    final movement = FinanceMovement(
      id: _uuid.v4(),
      type: MovementType.saida,
      amount: amount,
      occurredAt: now,
      category: payable.category,
      description: 'Pagamento: ${payable.name}',
      paymentMethod: paymentMethod,
      reference: _nullIfEmpty(reference),
      responsible: responsible,
      payableId: payable.id,
      notes: _nullIfEmpty(notes),
      createdOffline: true,
      syncStatus: 'PENDENTE',
      createdAt: now,
    );

    await database.db.transaction((txn) async {
      await txn.insert('finance_movements', movement.toDbMap());
      await txn.update(
        'payables',
        {
          'paid_amount': newPaid,
          'status':
              (fullyPaid ? PayableStatus.paga : payable.effectiveStatus).code,
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [payable.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.payablePaid,
        aggregateType: 'PAYABLE',
        aggregateId: payable.serverPayableId,
        payload: {
          'payable_id': payable.serverPayableId,
          if (payable.templateId != null) 'occurrence_id': payable.id,
          'paid_amount': amount,
          'total_paid': newPaid,
          'fully_paid': fullyPaid,
          'movement_id': movement.id,
          'movement_type': movement.type.code,
          'payment_method': paymentMethod.code,
          'reference': movement.reference,
          'occurred_at': now.toIso8601String(),
          'responsible': responsible,
        },
        occurredAt: now,
      );
    });
    return movement;
  }

  String? _nullIfEmpty(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }
}
