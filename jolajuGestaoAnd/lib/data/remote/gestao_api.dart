import 'package:uuid/uuid.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../local/local_store.dart';

/// Envia um evento pela outbox; devolve o erro se o servidor o recusou.
typedef EventSender = Future<String?> Function({
  required String eventType,
  required String aggregateType,
  required String aggregateId,
  required Map<String, Object?> payload,
});

/// Dados da gestão em Android, offline-first.
///
/// As leituras vêm da cópia local ([LocalStore]), que a sincronização
/// mantém atualizada a partir de `/sync/pull`; os ecrãs abrem logo, com ou
/// sem rede. As respostas são mapas JSON com os mesmos campos da API.
/// Todas as escritas ficam primeiro no telemóvel e seguem pela outbox
/// ([OutboxSync]): nada depende de haver rede.
class GestaoApi {
  GestaoApi(this._api, this.local);

  final ApiClient _api;
  final LocalStore local;
  static const _uuid = Uuid();

  /// Ligado à outbox no arranque (ver AppServices).
  late EventSender send;

  Future<void> _event(
    String type,
    String aggregateType,
    String id,
    Map<String, Object?> payload,
  ) async {
    final error = await send(
      eventType: type,
      aggregateType: aggregateType,
      aggregateId: id,
      payload: payload,
    );
    if (error != null) throw ApiException(message: error);
  }

  // Tipos de entidade guardados localmente (iguais aos do servidor).
  static const client_ = 'CLIENT';
  static const order_ = 'ORDER';
  static const delivery_ = 'DELIVERY';
  static const movement_ = 'FINANCIAL_MOVEMENT';
  static const bottle_ = 'BOTTLE';
  static const plan_ = 'PLAN';
  static const promotion_ = 'PROMOTION';
  static const subscription_ = 'SUBSCRIPTION';
  static const syncedTypes = {client_, order_, delivery_, movement_, bottle_};

  // ----------------------------------------------------------------- Clientes

  Future<List<Json>> clients({String? query, String? status}) async {
    final q = (query ?? '').trim().toLowerCase();
    final list =
        (await local.all(client_)).where((c) {
            if (status != null && c.str('status') != status) return false;
            if (q.isEmpty) return true;
            return c.str('name').toLowerCase().contains(q) ||
                c.str('phone').contains(q) ||
                c.str('code').toLowerCase().contains(q);
          }).toList()
          ..sort((a, b) => b.str('createdAt').compareTo(a.str('createdAt')));
    return list.take(100).toList();
  }

  Future<Json> client(String id) async =>
      await local.get(client_, id) ?? _map(await _api.get('/clients/$id'));

  Future<Json> checkPhone(String phone) async =>
      _map(await _api.get('/clients/check-phone', query: {'phone': phone}));

  // --------------------------------------------------------------- Encomendas

  Future<List<Json>> orders({String? status}) async {
    final list =
        (await local.all(order_))
            .where((o) => status == null || o.str('status') == status)
            .toList()
          ..sort((a, b) => b.str('createdAt').compareTo(a.str('createdAt')));
    return list.take(100).toList();
  }

  // ----------------------------------------------------------------- Entregas

  /// Entregas cujo dia (agendado ou remarcado) está em [from, to).
  Future<List<Json>> deliveries({
    DateTime? from,
    DateTime? to,
    String? status,
  }) async {
    DateTime? when(Json d) =>
        d.date('rescheduledFor') ?? d.date('scheduledFor');
    final list =
        (await local.all(delivery_)).where((d) {
          if (status != null && d.str('status') != status) return false;
          final at = when(d);
          if (from != null && (at == null || at.isBefore(from))) return false;
          if (to != null && (at == null || !at.isBefore(to))) return false;
          return true;
        }).toList()..sort((a, b) {
          final x = when(a), y = when(b);
          if (x == null || y == null) return 0;
          return x.compareTo(y);
        });
    return list;
  }

  Future<Json> delivery(String id) async =>
      await local.get(delivery_, id) ?? _map(await _api.get('/deliveries/$id'));

  Future<void> cancelDelivery(String id, String reason) async {
    await local.merge(delivery_, id, {'status': 'CANCELADA'});
    await _event('DELIVERY_CANCELLED', 'DELIVERY', id, {
      'delivery_id': id,
      'reason': reason,
    });
  }

  // ------------------------------------------------------------- Utilizadores

  /// Entregadores ativos (para atribuir entregas).
  Future<List<Json>> couriers() async => (await allCouriers())
      .where((u) => u.str('status', 'ACTIVE') == 'ACTIVE' && isCourier(u))
      .toList();

  static bool isCourier(Json u) =>
      (u['roles'] as List? ?? const ['COURIER']).contains('COURIER');

  /// Contas de entregador e operador, incluindo as desativadas.
  Future<List<Json>> allCouriers() async =>
      (await _cached('couriers', remoteCouriers))..sort(
        (a, b) => a
            .str('fullName')
            .toLowerCase()
            .compareTo(b.str('fullName').toLowerCase()),
      );

  Future<List<Json>> remoteCouriers() async => [
    for (final u in _list(await _api.get('/users')))
      if ((u['roles'] as List? ?? const []).any(
        (r) => r == 'COURIER' || r == 'OPERATOR',
      ))
        u,
  ];

  /// Cria ou altera a conta no telemóvel e envia pela fila.
  Future<void> saveCourier({
    String? id,
    required String fullName,
    String? username,
    String? password,
    String role = 'COURIER',
  }) async {
    final creating = id == null;
    id ??= _uuid.v4();
    final list = await allCouriers();
    final current = list.where((u) => u.str('id') == id).firstOrNull;
    await _saveCourierLocally({
      ...?current,
      'id': id,
      'fullName': fullName,
      if (creating) ...{
        'username': username,
        'status': 'ACTIVE',
        'roles': [role],
      },
    });
    await _event(creating ? 'COURIER_CREATED' : 'COURIER_UPDATED', 'USER', id, {
      'user_id': id,
      'full_name': fullName,
      if (creating) 'username': username,
      if (creating) 'password': password,
      if (creating) 'role': role,
    });
  }

  Future<void> setCourierActive(Json courier, bool active) async {
    final status = active ? 'ACTIVE' : 'DISABLED';
    await _saveCourierLocally({...courier, 'status': status});
    await _event('COURIER_UPDATED', 'USER', courier.str('id'), {
      'user_id': courier.str('id'),
      'status': status,
    });
  }

  Future<void> resetCourierPassword(String id, String password) => _event(
    'COURIER_PASSWORD_RESET',
    'USER',
    id,
    {'user_id': id, 'password': password},
  );

  Future<void> _saveCourierLocally(Json courier) async {
    final list = [
      for (final u in await allCouriers())
        if (u.str('id') != courier.str('id')) u,
      courier,
    ];
    await local.saveSnapshot('couriers', list);
  }

  // --------------------------------------------------------------- Financeiro

  /// Resumo calculado com os movimentos guardados no telemóvel.
  Future<Json> financeSummary(DateTime from, DateTime to) async {
    final names = {
      for (final c in await categories()) c.str('id'): c.str('name'),
    };
    var totalIn = 0.0, totalOut = 0.0;
    final byCategory = <String, Json>{};
    for (final m in await local.all(movement_)) {
      final at = m.date('occurredAt');
      if (at == null || at.isBefore(from) || !at.isBefore(to)) continue;
      final amount = m.amount('amount');
      final type = m.str('movementType');
      if (type == 'ENTRADA') {
        totalIn += amount;
      } else {
        totalOut += amount;
      }
      final key = '${m.str('categoryId')}|$type';
      final row = byCategory.putIfAbsent(
        key,
        () => {
          'categoryId': m['categoryId'],
          'name': names[m.str('categoryId')] ?? m.str('category', 'Outros'),
          'type': type,
          'total': 0.0,
        },
      );
      row['total'] = (row['total'] as double) + amount;
    }
    return {
      'totalIn': totalIn,
      'totalOut': totalOut,
      'balance': totalIn - totalOut,
      'byCategory': byCategory.values.toList(),
    };
  }

  Future<List<Json>> movements({int size = 50}) async {
    final list = await local.all(movement_)
      ..sort((a, b) => b.str('occurredAt').compareTo(a.str('occurredAt')));
    return list.take(size).toList();
  }

  Future<List<Json>> categories() => _cached('categories', remoteCategories);

  Future<List<Json>> remoteCategories() async =>
      _list(await _api.get('/finance/categories', query: {'active': 'true'}));

  /// Prestações em aberto de todas as contas, por vencimento.
  Future<List<Json>> openOccurrences() =>
      _cached('occurrences', remoteOccurrences);

  Future<List<Json>> remoteOccurrences() async =>
      _list(await _api.get('/finance/payable-occurrences'));

  // ---------------------------------------------------------------- Garrafões

  /// Totais por detentor e estado, a partir dos garrafões guardados.
  Future<List<Json>> bottleBalances() async {
    final counts = <String, int>{};
    for (final b in await local.all(bottle_)) {
      if (b['active'] == false) continue;
      final key = '${b.str('holderType')}|${b.str('physicalState')}';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return [
      for (final e in counts.entries)
        {
          'holderType': e.key.split('|')[0],
          'physicalState': e.key.split('|')[1],
          'quantity': e.value,
        },
    ];
  }

  /// Garrafões de um detentor (ex.: em nome de um cliente).
  Future<List<Json>> bottlesOf(
    String holderType, {
    String? holderId,
    int size = 50,
  }) async {
    final list =
        (await local.all(bottle_))
            .where(
              (b) =>
                  b['active'] != false &&
                  b.str('holderType') == holderType &&
                  (holderId == null || b.str('holderId') == holderId),
            )
            .toList()
          ..sort((a, b) => a.str('code').compareTo(b.str('code')));
    return list.take(size).toList();
  }

  /// Ajuste aprovado pela gestão (atribuir ou retirar um garrafão).
  Future<void> adjustBottle({
    required String bottleId,
    required String toState,
    required String toHolderType,
    String? toHolderId,
    required String reason,
  }) async {
    final bottle =
        await local.get(bottle_, bottleId) ?? const <String, dynamic>{};
    await local.merge(bottle_, bottleId, {
      'holderType': toHolderType,
      'holderId': toHolderId,
      'physicalState': toState,
    });
    await _event('BOTTLE_MOVEMENT_RECORDED', 'BOTTLE', bottleId, {
      'bottle_code': bottle.str('code'),
      'movement_type': 'ADJUSTMENT',
      'from_holder_type': bottle.str('holderType', 'ARMAZEM'),
      'to_holder_type': toHolderType,
      'to_holder_id': toHolderId,
      'state': toState,
      'notes': reason,
    });
  }

  Future<void> changeClientStatus(
    String id,
    String status, {
    String? reason,
  }) async {
    await local.merge(client_, id, {'status': status});
    await _event('CLIENT_STATUS_CHANGED', 'CLIENT', id, {
      'client_id': id,
      'to': status,
      if (reason != null) 'reason': reason,
    });
  }

  // ------------------------------------------- Planos, promoções, subscrições

  Future<List<Json>> plans() async => (await local.all(plan_))
    ..sort(
      (a, b) =>
          a.str('name').toLowerCase().compareTo(b.str('name').toLowerCase()),
    );

  Future<void> savePlan(String? id, Json body) async {
    id ??= _uuid.v4();
    await local.put(plan_, id, {
      ...?await local.get(plan_, id),
      ...body,
      'id': id,
    });
    await _event('PLAN_SAVED', 'PLAN', id, {
      'plan_id': id,
      'name': body['name'],
      'refills_per_cycle': body['refillsPerCycle'],
      'interval_days': body['intervalDays'],
      'bottles_per_refill': body['bottlesPerRefill'],
      'price': body['price'],
      'active': body['active'] ?? true,
    });
  }

  Future<List<Json>> promotions() async => (await local.all(promotion_))
    ..sort(
      (a, b) =>
          a.str('name').toLowerCase().compareTo(b.str('name').toLowerCase()),
    );

  Future<void> savePromotion(String? id, Json body) async {
    id ??= _uuid.v4();
    await local.put(promotion_, id, {
      ...?await local.get(promotion_, id),
      ...body,
      'id': id,
    });
    await _event('PROMOTION_SAVED', 'PROMOTION', id, {
      'promotion_id': id,
      'name': body['name'],
      'discount_percent': body['discountPercent'],
      'free_refills': body['freeRefills'],
      'starts_on': body['startsOn'],
      'ends_on': body['endsOn'],
      'active': body['active'] ?? true,
    });
  }

  /// Subscrições do cliente guardadas no telemóvel.
  Future<List<Json>> subscriptions(String clientId) async =>
      (await local.all(subscription_))
          .where((s) => s.str('clientId') == clientId)
          .toList()
        ..sort((a, b) => a.str('startsOn').compareTo(b.str('startsOn')));

  Future<void> subscribe({
    required String clientId,
    required String planId,
    String? promotionId,
    required DateTime startsOn,
  }) async {
    final id = _uuid.v4();
    final plan = await local.get(plan_, planId) ?? const <String, dynamic>{};
    final promo = promotionId == null
        ? null
        : await local.get(promotion_, promotionId);
    final discount = promo?.amount('discountPercent') ?? 0;
    final refills = (plan['refillsPerCycle'] as num?)?.toInt() ?? 0;
    final interval = (plan['intervalDays'] as num?)?.toInt() ?? 1;
    final free = (promo?['freeRefills'] as num?)?.toInt() ?? 0;
    // Visível já; a sincronização traz a versão do servidor com as entregas.
    await local.put(subscription_, id, {
      'id': id,
      'clientId': clientId,
      'planId': planId,
      'planName': plan.str('name'),
      'promotionId': promotionId,
      'promotionName': promo?.str('name'),
      'status': 'ATIVA',
      'startsOn': isoDay(startsOn),
      'cycleNumber': 1,
      'cycleStartsOn': isoDay(startsOn),
      'cycleEndsOn': isoDay(
        startsOn.add(Duration(days: (refills + free) * interval)),
      ),
      'refillsPerCycle': refills,
      'freeRefills': free,
      'intervalDays': interval,
      'bottlesPerRefill': plan['bottlesPerRefill'] ?? 1,
      'planPrice': plan.amount('price'),
      'discountPercent': discount,
      'price': plan.amount('price') * (100 - discount) / 100,
      'deliveriesInCycle': refills + free,
      'doneInCycle': 0,
      'nextDelivery': isoDay(startsOn),
    });
    await _event('SUBSCRIPTION_CREATED', 'SUBSCRIPTION', id, {
      'subscription_id': id,
      'client_id': clientId,
      'plan_id': planId,
      'promotion_id': promotionId,
      'starts_on': isoDay(startsOn),
    });
  }

  Future<void> endSubscription(String id, String reason) async {
    await local.merge(subscription_, id, {
      'status': 'ENCERRADA',
      'endReason': reason,
      'endedAt': DateTime.now().toUtc().toIso8601String(),
    });
    await _event('SUBSCRIPTION_ENDED', 'SUBSCRIPTION', id, {
      'subscription_id': id,
      'reason': reason,
    });
  }

  Future<void> extraDelivery(String id, DateTime date, int bottles) async {
    await _event('SUBSCRIPTION_EXTRA', 'SUBSCRIPTION', id, {
      'subscription_id': id,
      'date': isoDay(date),
      'bottles': bottles,
    });
  }

  static String isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------ Sincronização

  Future<List<Json>> push(
    String deviceId,
    List<Map<String, Object?>> events,
  ) async {
    final data = _map(
      await _api.post(
        '/sync/push',
        body: {'device_id': deviceId, 'events': events},
      ),
    );
    return [
      for (final r in (data['results'] as List? ?? const []))
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  /// Alterações do servidor desde o [cursor].
  Future<Json> pull(String? cursor) async => _map(
    await _api.get(
      '/sync/pull',
      query: {if (cursor != null) 'cursor': cursor, 'limit': '500'},
    ),
  );

  /// Atualiza as listas de apoio guardadas (entregadores, categorias,
  /// contas a pagar, planos e promoções).
  Future<void> refreshSnapshots() async {
    final sources = <String, Future<List<Json>> Function()>{
      'couriers': remoteCouriers,
      'categories': remoteCategories,
      'occurrences': remoteOccurrences,
    };
    for (final e in sources.entries) {
      try {
        await local.saveSnapshot(e.key, await e.value());
      } on ApiException catch (error) {
        if (error.isNetworkError) rethrow;
        // Sem permissão ou endpoint em falta: mantém o que está guardado.
      }
    }
    // Planos, promoções e subscrições (com o progresso do ciclo).
    final entities = <String, String>{
      plan_: '/plans',
      promotion_: '/promotions',
      subscription_: '/subscriptions',
    };
    for (final e in entities.entries) {
      try {
        final list = _list(await _api.get(e.value));
        await local.transaction((txn) async {
          for (final item in list) {
            await local.put(e.key, item.str('id'), item, txn: txn);
          }
        });
      } on ApiException catch (error) {
        if (error.isNetworkError) rethrow;
      }
    }
  }

  // -------------------------------------------------------------- Auxiliares

  /// Lista guardada; se ainda não houver, pede ao servidor e guarda.
  Future<List<Json>> _cached(
    String key,
    Future<List<Json>> Function() remote,
  ) async {
    final saved = await local.snapshot(key);
    if (saved != null) return _list(saved);
    try {
      final list = await remote();
      await local.saveSnapshot(key, list);
      return list;
    } on ApiException catch (error) {
      if (!error.isNetworkError) rethrow;
      return const []; // Sem rede e ainda nada guardado.
    }
  }

  static Json _map(Object? data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  static List<Json> _list(Object? data) => [
    if (data is List)
      for (final item in data)
        if (item is Map) Map<String, dynamic>.from(item),
  ];
}

typedef Json = Map<String, dynamic>;

/// Leitura segura de campos JSON.
extension JsonRead on Json {
  String str(String key, [String fallback = '']) =>
      this[key]?.toString() ?? fallback;
  double amount(String key) {
    final value = this[key];
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  DateTime? date(String key) =>
      DateTime.tryParse(this[key]?.toString() ?? '')?.toLocal();
}
