import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../local/app_database.dart';
import '../outbox/outbox_service.dart';

/// Planos, promoções, subscrições e garrafões, offline-first: lê e grava na
/// base local; cada alteração segue pela outbox. O servidor só atualiza a
/// cópia local em segundo plano ([refreshFromServer]).
class OfflineCatalog {
  OfflineCatalog({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  static const _uuid = Uuid();

  static const plan = 'PLAN';
  static const promotion = 'PROMOTION';
  static const subscription = 'SUBSCRIPTION';
  static const bottle = 'BOTTLE';

  // ---------------------------------------------------------------- Leitura

  Future<List<Map<String, dynamic>>> _all(String type) async {
    final rows = await database.db.query(
      'entities',
      columns: ['json'],
      where: 'type = ?',
      whereArgs: [type],
    );
    return [
      for (final r in rows)
        Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map),
    ];
  }

  Future<Map<String, dynamic>?> _get(String type, String id) async {
    final rows = await database.db.query(
      'entities',
      columns: ['json'],
      where: 'type = ? AND id = ?',
      whereArgs: [type, id],
    );
    return rows.isEmpty
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(rows.first['json'] as String) as Map,
          );
  }

  Future<void> _put(
    DatabaseExecutor db,
    String type,
    String id,
    Map<String, dynamic> json,
  ) => db.insert('entities', {
    'type': type,
    'id': id,
    'json': jsonEncode(json),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  static int _byName(Map<String, dynamic> a, Map<String, dynamic> b) =>
      '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase());

  /// Planos de 30 dias (ids fixos, iguais aos do servidor).
  static const defaultPlans = [
    {
      'id': '00000000-0000-4000-9000-000000000001',
      'name': 'Plano Normal (5 em 5 dias)',
      'refillsPerCycle': 6,
      'intervalDays': 5,
      'bottlesPerRefill': 1,
      'price': 6000,
      'active': true,
    },
    {
      'id': '00000000-0000-4000-9000-000000000002',
      'name': 'Plano 3 em 3 dias',
      'refillsPerCycle': 10,
      'intervalDays': 3,
      'bottlesPerRefill': 1,
      'price': 9000,
      'active': true,
    },
  ];

  Future<List<Map<String, dynamic>>> listPlans() async {
    final saved = await _all(plan);
    return [
      ...saved,
      for (final d in defaultPlans)
        if (!saved.any((p) => p['id'] == d['id'])) Map<String, dynamic>.from(d),
    ]..sort(_byName);
  }

  Future<List<Map<String, dynamic>>> listPromotions() async =>
      (await _all(promotion))..sort(_byName);

  /// Todas as subscrições guardadas (lista de clientes do operador).
  Future<List<Map<String, dynamic>>> allSubscriptions() => _all(subscription);

  Future<List<Map<String, dynamic>>> subscriptionsOf(String clientId) async =>
      (await _all(subscription))
          .where((s) => s['clientId']?.toString() == clientId)
          .toList()
        ..sort((a, b) => '${b['startsOn']}'.compareTo('${a['startsOn']}'));

  Future<List<Map<String, dynamic>>> bottlesOf({
    required String holderType,
    String? holderId,
    int size = 50,
  }) async {
    final list =
        (await _all(bottle))
            .where(
              (b) =>
                  b['active'] != false &&
                  b['holderType'] == holderType &&
                  (holderId == null || b['holderId']?.toString() == holderId),
            )
            .toList()
          ..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
    return list.take(size).toList();
  }

  /// Todos os garrafões não apagados, por código.
  Future<List<Map<String, dynamic>>> allBottles() async =>
      (await _all(bottle)).where((b) => b['deletedAt'] == null).toList()
        ..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));

  // ---------------------------------------------------------------- Escrita

  /// Corrige a etiqueta e a condição de um garrafão.
  Future<void> updateBottle(
    Map<String, dynamic> current, {
    required String code,
    required String condition,
  }) async {
    final id = current['id'].toString();
    final cleanCode = code.trim().toUpperCase();
    final taken = (await allBottles()).any(
      (b) => b['id'] != id && '${b['code']}'.toUpperCase() == cleanCode,
    );
    if (taken) {
      throw const FormatException('Já existe outro garrafão com este código.');
    }
    await _write(
      bottle,
      id,
      {...current, 'code': cleanCode, 'condition': condition},
      'BOTTLE_UPDATED',
      'BOTTLE',
      {'bottle_id': id, 'code': cleanCode, 'condition': condition},
    );
  }

  /// Apaga o garrafão: sai do stock; os movimentos antigos ficam.
  Future<void> deleteBottle(Map<String, dynamic> current) async {
    final id = current['id'].toString();
    await _write(
      bottle,
      id,
      {
        ...current,
        'active': false,
        'deletedAt': DateTime.now().toUtc().toIso8601String(),
      },
      'BOTTLE_DELETED',
      'BOTTLE',
      {'bottle_id': id},
    );
  }

  /// Grava localmente e põe o evento na outbox, na mesma transação.
  Future<void> _write(
    String type,
    String id,
    Map<String, dynamic>? json,
    String eventType,
    String aggregateType,
    Map<String, dynamic> payload,
  ) async {
    await database.db.transaction((txn) async {
      if (json != null) await _put(txn, type, id, json);
      await outbox.enqueue(
        txn,
        eventType: eventType,
        aggregateType: aggregateType,
        aggregateId: id,
        payload: payload,
      );
    });
  }

  Future<void> savePlan({
    String? id,
    required Map<String, dynamic> body,
  }) async {
    id ??= _uuid.v4();
    await _write(
      plan,
      id,
      {...?await _get(plan, id), ...body, 'id': id},
      'PLAN_SAVED',
      'PLAN',
      {
        'plan_id': id,
        'name': body['name'],
        'refills_per_cycle': body['refillsPerCycle'],
        'interval_days': body['intervalDays'],
        'bottles_per_refill': body['bottlesPerRefill'],
        'price': body['price'],
        'active': body['active'] ?? true,
      },
    );
  }

  Future<void> savePromotion({
    String? id,
    required Map<String, dynamic> body,
  }) async {
    id ??= _uuid.v4();
    await _write(
      promotion,
      id,
      {...?await _get(promotion, id), ...body, 'id': id},
      'PROMOTION_SAVED',
      'PROMOTION',
      {
        'promotion_id': id,
        'name': body['name'],
        'discount_percent': body['discountPercent'],
        'free_refills': body['freeRefills'],
        'starts_on': body['startsOn'],
        'ends_on': body['endsOn'],
        'active': body['active'] ?? true,
      },
    );
  }

  Future<void> subscribe({
    required String clientId,
    required String planId,
    String? promotionId,
    required DateTime startsOn,
  }) async {
    final id = _uuid.v4();
    final p = (await listPlans()).firstWhere(
      (x) => x['id'] == planId,
      orElse: () => const <String, dynamic>{},
    );
    final promo = promotionId == null
        ? null
        : await _get(promotion, promotionId);
    num n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
    final refills = n(p['refillsPerCycle']).toInt();
    final interval = n(p['intervalDays']).toInt().clamp(1, 365);
    final free = n(promo?['freeRefills']).toInt();
    final discount = n(promo?['discountPercent']);
    final price = n(p['price']);
    final start = _day(startsOn);
    // Visível já; a sincronização traz a versão do servidor com as entregas.
    await _write(
      subscription,
      id,
      {
        'id': id,
        'clientId': clientId,
        'planId': planId,
        'planName': p['name'],
        'promotionId': promotionId,
        'promotionName': promo?['name'],
        'status': 'ATIVA',
        'startsOn': start,
        'cycleNumber': 1,
        'cycleStartsOn': start,
        'cycleEndsOn': _day(
          startsOn.add(Duration(days: (refills + free) * interval)),
        ),
        'refillsPerCycle': refills,
        'freeRefills': free,
        'intervalDays': interval,
        'bottlesPerRefill': p['bottlesPerRefill'] ?? 1,
        'planPrice': price,
        'discountPercent': discount,
        'price': price * (100 - discount) / 100,
        'deliveriesInCycle': refills + free,
        'doneInCycle': 0,
        'nextDelivery': start,
      },
      'SUBSCRIPTION_CREATED',
      'SUBSCRIPTION',
      {
        'subscription_id': id,
        'client_id': clientId,
        'plan_id': planId,
        'promotion_id': ?promotionId,
        'starts_on': start,
      },
    );
  }

  Future<void> endSubscription(String id, String reason) async {
    await _write(
      subscription,
      id,
      {
        ...?await _get(subscription, id),
        'status': 'ENCERRADA',
        'endReason': reason,
        'endedAt': DateTime.now().toUtc().toIso8601String(),
      },
      'SUBSCRIPTION_ENDED',
      'SUBSCRIPTION',
      {'subscription_id': id, 'reason': reason},
    );
  }

  /// Apaga o plano. As subscrições já feitas guardam os valores dele.
  Future<void> deletePlan(String id) =>
      _delete(plan, id, 'PLAN_DELETED', 'PLAN', 'plan_id');

  Future<void> deletePromotion(String id) =>
      _delete(promotion, id, 'PROMOTION_DELETED', 'PROMOTION', 'promotion_id');

  /// Apaga a subscrição (o servidor termina-a antes, se estiver ativa).
  Future<void> deleteSubscription(String id) => _delete(
    subscription,
    id,
    'SUBSCRIPTION_DELETED',
    'SUBSCRIPTION',
    'subscription_id',
  );

  Future<void> _delete(
    String type,
    String id,
    String eventType,
    String aggregateType,
    String field,
  ) async {
    await database.db.transaction((txn) async {
      await txn.delete(
        'entities',
        where: 'type = ? AND id = ?',
        whereArgs: [type, id],
      );
      await outbox.enqueue(
        txn,
        eventType: eventType,
        aggregateType: aggregateType,
        aggregateId: id,
        payload: {field: id},
      );
    });
  }

  Future<void> extraDelivery(String id, DateTime date, int bottles) => _write(
    subscription,
    id,
    null,
    'SUBSCRIPTION_EXTRA',
    'SUBSCRIPTION',
    {'subscription_id': id, 'date': _day(date), 'bottles': bottles},
  );

  /// Ajuste aprovado pela gestão (atribuir ou retirar um garrafão).
  Future<void> adjustBottles({
    required List<String> bottleIds,
    required String toState,
    required String toHolderType,
    String? toHolderId,
    required String reason,
  }) async {
    for (final bottleId in bottleIds) {
      final b = await _get(bottle, bottleId) ?? <String, dynamic>{};
      await _write(
        bottle,
        bottleId,
        {
          ...b,
          'id': bottleId,
          'holderType': toHolderType,
          'holderId': toHolderId,
          'physicalState': toState,
        },
        'BOTTLE_MOVEMENT_RECORDED',
        'BOTTLE',
        {
          'bottle_code': b['code'],
          'movement_type': 'ADJUSTMENT',
          'from_holder_type': b['holderType'] ?? 'ARMAZEM',
          'to_holder_type': toHolderType,
          'to_holder_id': ?toHolderId,
          'state': toState,
          'notes': reason,
        },
      );
    }
  }

  // ------------------------------------------------------- Cópia do servidor

  /// Atualiza a cópia local com o servidor (em segundo plano, depois de
  /// sincronizar). Sem ligação, não faz nada.
  Future<void> refreshFromServer(ApiClient api) async {
    if (!api.hasSession) return;
    try {
      final lists = <String, List<Map<String, dynamic>>>{
        plan: await api.listPlans(),
        promotion: await api.listPromotions(),
        subscription: await api.allSubscriptions(),
        bottle: await api.allBottles(),
      };
      await database.db.transaction((txn) async {
        // O que este aparelho ainda não enviou mantém-se como está.
        final pending = {
          for (final r in await txn.query(
            'outbox',
            columns: ['aggregate_id'],
            where: "status IN ('PENDENTE', 'ENVIADO')",
          ))
            r['aggregate_id'].toString(),
        };
        // O que foi apagado noutro aparelho deixa de vir do servidor.
        final marks = pending.map((_) => '?').join(',');
        await txn.delete(
          'entities',
          where:
              'type IN (?, ?, ?, ?)${pending.isEmpty ? '' : ' AND id NOT IN ($marks)'}',
          whereArgs: [plan, promotion, subscription, bottle, ...pending],
        );
        for (final e in lists.entries) {
          for (final item in e.value) {
            final id = item['id']?.toString();
            if (id == null || id.isEmpty) continue;
            if (pending.contains(id)) continue;
            await _put(txn, e.key, id, item);
          }
        }
      });
    } on ApiException {
      // Sem ligação ou sem permissão: fica a cópia que já existe.
    }
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
