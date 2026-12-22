import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/app_database.dart';
import '../models/client.dart';
import '../models/delivery.dart';
import '../models/finance.dart';
import '../models/order.dart';

/// Aplica na base local as alterações recebidas por `GET /sync/pull`.
///
/// O servidor é a fonte de verdade: cada alteração substitui a cópia local.
/// O formato de `data` é o DTO de resposta da API (camelCase), por tipo:
/// `CLIENT`, `ORDER`, `DELIVERY`, `FINANCE_CATEGORY`, `FINANCIAL_MOVEMENT`,
/// `PAYABLE` e `PAYABLE_OCCURRENCE`. Os restantes tipos são ignorados.
///
/// Os campos de apresentação que a API não envia (nome do cliente, nome da
/// categoria, entregador) são resolvidos a partir das tabelas locais.
class RemoteChangeApplier {
  RemoteChangeApplier({required this.database});

  final AppDatabase database;

  static const String _accepted = 'ACEITE';

  /// Devolve `true` se a alteração foi aplicada.
  Future<bool> apply(Map<String, dynamic> change) async {
    final type = (change['entity_type'] ?? change['entityType'] ?? '')
        .toString()
        .toUpperCase();
    final raw = change['data'];
    if (raw is! Map) return false;
    final data = Map<String, dynamic>.from(raw);
    if (_text(data['id']) == null) return false;

    final db = database.db;
    final operation = (change['operation'] ?? '').toString().toUpperCase();
    if (operation == 'DELETED' && type != 'CLIENT') {
      return db.transaction((txn) => _applyDeleted(txn, type, data));
    }
    return db.transaction((txn) async {
      switch (type) {
        case 'USER':
          await _applyUser(txn, data);
        case 'CLIENT':
          await _upsert(txn, 'clients', {
            ...Client.fromApiJson(data).toDbMap(),
            'customer_type': ?_text(data['customerType']),
            'deleted_at': _text(data['deletedAt']),
          });
        case 'ORDER':
          await _applyOrder(txn, data);
        case 'DELIVERY':
          await _applyDelivery(txn, data);
        case 'FINANCE_CATEGORY':
          await _applyCategory(txn, data);
        case 'FINANCIAL_MOVEMENT':
          await _applyMovement(txn, data);
        case 'PAYABLE':
          await _applyPayable(txn, data);
        case 'PAYABLE_OCCURRENCE':
          await _applyOccurrence(txn, data);
        case 'SMS':
          await _applySms(txn, data);
        default:
          return false;
      }
      return true;
    });
  }

  /// Registo apagado noutro aparelho: sai também daqui.
  Future<bool> _applyDeleted(
    Transaction txn,
    String type,
    Map<String, dynamic> data,
  ) async {
    final id = _text(data['id'])!;
    final table = switch (type) {
      'ORDER' => 'orders',
      'DELIVERY' => 'deliveries',
      'FINANCIAL_MOVEMENT' => 'finance_movements',
      'FINANCE_CATEGORY' => 'finance_categories',
      'PAYABLE' => 'remote_payables',
      'PAYABLE_OCCURRENCE' => 'payables',
      _ => null,
    };
    if (table == null) return false;
    await txn.delete(table, where: 'id = ?', whereArgs: [id]);
    if (type == 'PAYABLE') {
      await txn.delete('payables', where: 'payable_id = ?', whereArgs: [id]);
    }
    return true;
  }

  // ------------------------------------------------------------- Utilizadores

  Future<void> _applyUser(Transaction txn, Map<String, dynamic> data) async {
    final id = _text(data['id'])!;
    final username = _text(data['username']);
    if (username == null) return;
    final roles = [
      for (final r in (data['roles'] as List? ?? const [])) r.toString(),
    ]..sort();
    final values = <String, Object?>{
      'username': username,
      'email': _text(data['email']),
      'full_name': _text(data['fullName']) ?? username,
      'roles_json': jsonEncode(roles),
      'status': _text(data['status']) ?? 'ACTIVE',
      'cached_at': DateTime.now().toUtc().toIso8601String(),
    };
    final updated = await txn.update(
      'users',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      await txn.delete('users', where: 'username = ?', whereArgs: [username]);
      await txn.insert('users', {'id': id, ...values});
    }
    // Atualiza o nome mostrado nas entregas já atribuídas a este utilizador.
    await txn.update(
      'deliveries',
      {'courier_name': values['full_name']},
      where: 'courier_id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------------- Encomendas

  Future<void> _applyOrder(Transaction txn, Map<String, dynamic> data) async {
    final id = _text(data['id'])!;
    final existing = await _findById(txn, 'orders', id);
    final clientId = _text(data['clientId']) ?? '';
    final client = await _findById(txn, 'clients', clientId);

    final items = _list(data['items']);
    final quantity = items.fold<int>(
      0,
      (sum, item) => sum + _int(item['quantity']),
    );
    final description = items.isEmpty
        ? (existing?['description'] as String? ?? '')
        : items
              .map(
                (item) =>
                    '${_int(item['quantity'])}× ${_text(item['description']) ?? 'Item'}',
              )
              .join(', ');

    final order = Order(
      id: id,
      code: _text(data['code']) ?? existing?['code'] as String? ?? '',
      clientId: clientId,
      clientName:
          client?['name'] as String? ??
          existing?['client_name'] as String? ??
          '',
      clientPhone:
          client?['phone'] as String? ??
          existing?['client_phone'] as String? ??
          '',
      status: OrderStatus.fromServerCode(_text(data['status'])),
      description: description,
      bottlesFull: items.isEmpty
          ? (existing?['bottles_full'] as int? ?? 0)
          : quantity,
      // A API não devolve vazios a recolher; mantém-se o valor local.
      bottlesEmpty: existing?['bottles_empty'] as int? ?? 0,
      totalAmount: _double(data['totalAmount']),
      notes: _text(data['notes']),
      deliveryId: existing?['delivery_id'] as String?,
      createdAt: _date(data['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _date(data['updatedAt']) ?? DateTime.now().toUtc(),
      syncStatus: _accepted,
    );
    await _upsert(txn, 'orders', order.toDbMap());
  }

  // ----------------------------------------------------------------- Entregas

  Future<void> _applyDelivery(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final id = _text(data['id'])!;
    final existing = await _findById(txn, 'deliveries', id);
    final orderId = _text(data['orderId']) ?? '';
    final order = await _findById(txn, 'orders', orderId);
    final clientId =
        order?['client_id'] as String? ??
        _text(data['clientId']) ??
        existing?['client_id'] as String? ??
        '';
    final client = await _findById(txn, 'clients', clientId);
    final courier = await _findById(
      txn,
      'users',
      _text(data['courierId']) ?? '',
    );

    final items = _list(data['items']);
    final delivered = items.fold<int>(
      0,
      (sum, item) => sum + _int(item['quantityDelivered']),
    );
    final notes = [
      _text(data['notes']),
      _text(data['failureReason']),
    ].whereType<String>().join(' · ');

    final delivery = Delivery(
      id: id,
      code: _text(data['code']) ?? existing?['code'] as String? ?? '',
      orderId: orderId,
      clientId: clientId,
      clientName:
          client?['name'] as String? ??
          _text(data['clientName']) ??
          order?['client_name'] as String? ??
          existing?['client_name'] as String? ??
          '',
      clientPhone:
          client?['phone'] as String? ??
          _text(data['clientPhone']) ??
          order?['client_phone'] as String? ??
          existing?['client_phone'] as String? ??
          '',
      courierName:
          courier?['full_name'] as String? ??
          _text(data['courierName']) ??
          (_text(data['courierId']) == null
              ? ''
              : existing?['courier_name'] as String? ?? ''),
      courierId: _text(data['courierId']),
      status: DeliveryStatus.fromServerCode(_text(data['status'])),
      scheduledAt:
          _date(data['rescheduledFor']) ??
          _date(data['scheduledFor']) ??
          DateTime.now().toUtc(),
      completedAt: _date(data['completedAt']),
      bottlesDelivered: items.isEmpty
          ? (existing?['bottles_delivered'] as int? ?? 0)
          : delivered,
      // Recolhas e valor cobrado chegam por outros canais (movimentos).
      bottlesCollected: existing?['bottles_collected'] as int? ?? 0,
      amountCollected: (existing?['amount_collected'] as num?)?.toDouble() ?? 0,
      notes: notes.isEmpty ? null : notes,
      createdAt: _date(data['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _date(data['updatedAt']) ?? DateTime.now().toUtc(),
      syncStatus: _accepted,
    );
    await _upsert(txn, 'deliveries', delivery.toDbMap());
    if (order != null) {
      await txn.update(
        'orders',
        {'delivery_id': id},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    }
  }

  // --------------------------------------------------------------- Financeiro

  Future<void> _applyCategory(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    await _upsert(txn, 'finance_categories', {
      'id': _text(data['id']),
      'name': _text(data['name']) ?? '',
      'movement_type': _text(data['type']) ?? _text(data['movementType']),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _applyMovement(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final id = _text(data['id'])!;
    final existing = await _findById(txn, 'finance_movements', id);
    final category = await _findById(
      txn,
      'finance_categories',
      _text(data['categoryId']) ?? '',
    );
    final responsible = await _findById(
      txn,
      'users',
      _text(data['responsibleId']) ?? '',
    );
    final occurrenceId = _text(data['payableOccurrenceId']);

    final movement = FinanceMovement(
      id: id,
      type: MovementType.fromCode(_text(data['movementType'])),
      amount: _double(data['amount']),
      occurredAt: _date(data['occurredAt']) ?? DateTime.now().toUtc(),
      category:
          category?['name'] as String? ??
          existing?['category'] as String? ??
          'Sem categoria',
      description: _text(data['description']) ?? '',
      paymentMethod: PaymentMethod.fromCode(_text(data['paymentMethod'])),
      reference: _text(data['reference']),
      responsible:
          responsible?['full_name'] as String? ??
          existing?['responsible'] as String? ??
          '',
      clientId: _text(data['clientId']),
      orderId: _text(data['orderId']),
      payableId: occurrenceId ?? existing?['payable_id'] as String?,
      notes: existing?['notes'] as String?,
      createdOffline: data['createdOffline'] == true,
      syncStatus: _accepted,
      createdAt: _date(data['createdAt']),
    );
    await _upsert(txn, 'finance_movements', movement.toDbMap());

    // Pagamento recebido numa entrega: reflete o valor cobrado na entrega.
    final deliveryId = _text(data['deliveryId']);
    // Uma encomenda tem uma única entrega, por isso soma-se por encomenda.
    if (deliveryId != null &&
        movement.orderId != null &&
        movement.type == MovementType.entrada) {
      final total = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS total FROM finance_movements '
        "WHERE movement_type = 'ENTRADA' AND order_id = ?",
        [movement.orderId],
      );
      await txn.update(
        'deliveries',
        {'amount_collected': (total.first['total'] as num?)?.toDouble() ?? 0},
        where: 'id = ?',
        whereArgs: [deliveryId],
      );
    }
  }

  /// `PAYABLE` é o modelo da conta; as linhas locais são as ocorrências.
  Future<void> _applyPayable(Transaction txn, Map<String, dynamic> data) async {
    final id = _text(data['id'])!;
    final row = {
      'id': id,
      'name': _text(data['name']) ?? '',
      'payee': _text(data['payee']) ?? _text(data['name']) ?? '',
      'category_id': _text(data['categoryId']),
      'payable_type': _text(data['payableType']) ?? PayableType.pontual.code,
      'recurrence': _text(data['recurrence']) ?? 'NENHUMA',
      'notes': _text(data['notes']),
      'active': data['active'] == false ? 0 : 1,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    await _upsert(txn, 'remote_payables', row);

    final category = await _findById(
      txn,
      'finance_categories',
      row['category_id'] as String? ?? '',
    );
    // Propaga nome/beneficiário às ocorrências já conhecidas.
    await txn.update(
      'payables',
      {
        'name': row['name'],
        'payee': row['payee'],
        'payable_type': row['payable_type'],
        'recurrence': row['recurrence'],
        'notes': row['notes'],
        if (category != null) 'category': category['name'],
      },
      where: 'payable_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> _applyOccurrence(
    Transaction txn,
    Map<String, dynamic> data,
  ) async {
    final id = _text(data['id'])!;
    final payableId = _text(data['payableId']);
    if (payableId == null) return;

    final template = await _findById(txn, 'remote_payables', payableId);
    // Conta criada neste dispositivo: a linha provisória usa o id da conta.
    final placeholder = await _findById(txn, 'payables', payableId);
    final existing = await _findById(txn, 'payables', id) ?? placeholder;
    final category = await _findById(
      txn,
      'finance_categories',
      template?['category_id'] as String? ?? '',
    );

    final expected = data['confirmedAmount'] ?? data['expectedAmount'];
    final payable = Payable(
      id: id,
      templateId: payableId,
      name: template?['name'] as String? ?? existing?['name'] as String? ?? '',
      payee:
          template?['payee'] as String? ?? existing?['payee'] as String? ?? '',
      category:
          category?['name'] as String? ??
          existing?['category'] as String? ??
          'Contas a pagar',
      payableType: PayableType.fromCode(
        template?['payable_type'] as String? ??
            existing?['payable_type'] as String?,
      ),
      estimatedAmount: _double(expected),
      dueDate: _date(data['dueDate']) ?? DateTime.now().toUtc(),
      alertDate:
          _date(data['alertDate']) ??
          _date(data['dueDate']) ??
          DateTime.now().toUtc(),
      status: PayableStatus.fromCode(_text(data['status'])),
      paidAmount: _double(data['paidAmount']),
      recurrence:
          template?['recurrence'] as String? ??
          existing?['recurrence'] as String? ??
          'NENHUMA',
      notes: template?['notes'] as String? ?? existing?['notes'] as String?,
      createdAt: _date(data['createdAt']) ?? DateTime.now().toUtc(),
      syncStatus: _accepted,
    );

    if (placeholder != null && payableId != id) {
      await txn.update(
        'finance_movements',
        {'payable_id': id},
        where: 'payable_id = ?',
        whereArgs: [payableId],
      );
      await txn.delete('payables', where: 'id = ?', whereArgs: [payableId]);
    }
    await _upsert(txn, 'payables', payable.toDbMap());
  }

  // ---------------------------------------------------------------- Auxiliares

  // ---------------------------------------------------------------------- SMS

  /// Estado de um SMS enviado pelo servidor (mantém o nome do cliente local).
  Future<void> _applySms(Transaction txn, Map<String, dynamic> data) async {
    final id = _text(data['id'])!;
    final current = await _findById(txn, 'sms_messages', id);
    await _upsert(txn, 'sms_messages', {
      'id': id,
      'client_id': _text(data['clientId']),
      'client_name': current?['client_name'],
      'phone': _text(data['phone']) ?? current?['phone'] ?? '',
      'text': _text(data['text']) ?? current?['text'] ?? '',
      'status': _text(data['status']) ?? 'PENDENTE',
      'error': _text(data['error']),
      'created_at':
          _text(data['createdAt']) ?? DateTime.now().toUtc().toIso8601String(),
      'sent_at': _text(data['sentAt']),
    });
  }

  Future<void> _upsert(
    Transaction txn,
    String table,
    Map<String, Object?> row,
  ) {
    return txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, Object?>?> _findById(
    Transaction txn,
    String table,
    String id,
  ) async {
    if (id.isEmpty) return null;
    final rows = await txn.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  static int _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;

  static double _double(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;

  static DateTime? _date(Object? value) {
    final text = _text(value);
    return text == null ? null : DateTime.tryParse(text)?.toUtc();
  }

  static List<Map<String, dynamic>> _list(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }
}
