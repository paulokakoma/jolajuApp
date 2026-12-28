import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
  static const sms_ = 'SMS';
  static const syncedTypes = {
    client_,
    order_,
    delivery_,
    movement_,
    bottle_,
    sms_,
  };

  // ----------------------------------------------------------------- Clientes

  Future<List<Json>> clients({
    String? query,
    String? status,
    int limit = 100,
  }) async {
    final q = (query ?? '').trim().toLowerCase();
    final list =
        (await local.all(client_)).where((c) {
            if (c['deletedAt'] != null) return false;
            if (status != null && c.str('status') != status) return false;
            if (q.isEmpty) return true;
            return c.str('name').toLowerCase().contains(q) ||
                c.str('phone').contains(q) ||
                c.str('code').toLowerCase().contains(q);
          }).toList()
          ..sort((a, b) => b.str('createdAt').compareTo(a.str('createdAt')));
    return list.take(limit).toList();
  }

  Future<Json> client(String id) async =>
      await local.get(client_, id) ?? await _remoteOr('/clients/$id', id);

  Future<Json> checkPhone(String phone) async =>
      _map(await _api.get('/clients/check-phone', query: {'phone': phone}));

  // --------------------------------------------------------------- Encomendas

  Future<List<Json>> orders({String? status}) async {
    final list =
        (await local.all(order_))
            .where((o) => status == null || o.str('status') == status)
            .toList()
          ..sort((a, b) => b.str('createdAt').compareTo(a.str('createdAt')));
    // Com o nome do cliente (as encomendas do servidor só trazem o id).
    final names = {
      for (final c in await local.all(client_)) c.str('id'): c.str('name'),
    };
    return [
      for (final o in list)
        {...o, 'clientName': names[o.str('clientId')] ?? ''},
    ];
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
      await local.get(delivery_, id) ?? await _remoteOr('/deliveries/$id', id);

  /// Registo que ainda não está no telemóvel: tenta o servidor; sem rede,
  /// devolve só o id (o ecrã mostra o que houver, sem erro).
  Future<Json> _remoteOr(String path, String id) async {
    try {
      return _map(await _api.get(path));
    } on ApiException catch (error) {
      if (!error.isNetworkError) rethrow;
      return {'id': id};
    }
  }

  Future<void> cancelDelivery(String id, String reason) async {
    await local.merge(delivery_, id, {'status': 'CANCELADA'});
    await _event('DELIVERY_CANCELLED', 'DELIVERY', id, {
      'delivery_id': id,
      'reason': reason,
    });
  }

  /// Entrega ainda por fazer.
  static bool isOpen(Json d) =>
      !const {'CONCLUIDA', 'PARCIAL', 'CANCELADA'}.contains(d.str('status'));

  /// Dia da entrega (o remarcado, se houver).
  static DateTime? dayOf(Json d) =>
      d.date('rescheduledFor') ?? d.date('scheduledFor');

  /// Próximas entregas: só a mais antiga por fazer de cada cliente (a
  /// seguinte aparece quando esta for feita ou cancelada), de clientes que
  /// existem, da mais antiga para a mais recente.
  Future<List<Json>> nextDeliveries() async {
    final alive = {
      for (final c in await local.all(client_))
        if (c['deletedAt'] == null) c.str('id'),
    };
    final open =
        (await local.all(delivery_))
            .where((d) => isOpen(d) && alive.contains(d.str('clientId')))
            .toList()
          ..sort(
            (a, b) => (dayOf(a) ?? DateTime(9999)).compareTo(
              dayOf(b) ?? DateTime(9999),
            ),
          );
    final seen = <String>{};
    return [
      for (final d in open)
        if (seen.add(d.str('clientId'))) d,
    ];
  }

  /// Entregas feitas (ou canceladas) nos últimos [days] dias, da mais
  /// recente para a mais antiga.
  Future<List<Json>> doneDeliveries({int days = 30}) async {
    final from = DateTime.now().subtract(Duration(days: days));
    final list =
        (await local.all(delivery_)).where((d) {
          if (isOpen(d)) return false;
          final at = d.date('completedAt') ?? dayOf(d);
          return at != null && at.isAfter(from);
        }).toList()..sort(
          (a, b) => (b.date('completedAt') ?? dayOf(b) ?? DateTime(0))
              .compareTo(a.date('completedAt') ?? dayOf(a) ?? DateTime(0)),
        );
    return list;
  }

  /// O gestor ou o operador marca a entrega como feita (a encomenda fica
  /// concluída e o servidor marca a seguinte do plano).
  Future<void> completeDelivery(Json d) async {
    final id = d.str('id');
    await local.merge(delivery_, id, {
      'status': 'CONCLUIDA',
      'completedAt': DateTime.now().toUtc().toIso8601String(),
    });
    final orderId = d.str('orderId');
    if (orderId.isNotEmpty) {
      await local.merge(order_, orderId, {'status': 'CONCLUIDA'});
    }
    await _event('DELIVERY_COMPLETED', 'DELIVERY', id, {
      'delivery_id': id,
      'order_id': orderId,
      'client_id': d.str('clientId'),
      'from': d.str('status'),
      'to': 'CONCLUIDA',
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

  /// Contas guardadas neste telemóvel, sem contactar o servidor.
  Future<List<Json>> localCouriers() async {
    final saved = await local.snapshot('couriers');
    return saved == null ? const [] : _list(saved);
  }

  /// Cria a conta de operador no telemóvel, sem fila de envio: quem cria a
  /// conta no servidor é o bootstrap. Assim o cadastro feito offline segue
  /// assim que a internet volta, com uma conta que o servidor conhece.
  Future<String> createLocalOperator({
    required String username,
    required String fullName,
  }) async {
    final id = _uuid.v4();
    final list = [
      ...await localCouriers(),
      {
        'id': id,
        'username': username,
        'fullName': fullName,
        'status': 'ACTIVE',
        'roles': ['OPERATOR'],
      },
    ];
    await local.saveSnapshot('couriers', list);
    return id;
  }

  /// Cria ou altera a conta no telemóvel e envia pela fila. Devolve o id.
  Future<String> saveCourier({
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
    if (creating &&
        list.any(
          (u) => (u['roles'] as List? ?? const ['COURIER']).contains(role),
        )) {
      throw ApiException(
        message:
            'Já existe uma conta de ${role == 'OPERATOR' ? 'operador' : 'entregador'}. '
            'Altere-a ou apague-a.',
      );
    }
    await _saveCourierLocally({
      ...?current,
      'id': id,
      'fullName': fullName,
      'username': ?username,
      if (creating) ...{
        'status': 'ACTIVE',
        'roles': [role],
      },
    });
    await _event(creating ? 'COURIER_CREATED' : 'COURIER_UPDATED', 'USER', id, {
      'user_id': id,
      'full_name': fullName,
      'username': ?username,
      if (creating) 'password': password,
      if (creating) 'role': role,
    });
    if (creating && password != null) await _keepPassword(id, password);
    return id;
  }

  /// Apaga a conta. Os registos que fez ficam (sem autor).
  Future<void> deleteCourier(String id) async {
    final list = [
      for (final u in await allCouriers())
        if (u.str('id') != id) u,
    ];
    await local.saveSnapshot('couriers', list);
    await _event('COURIER_DELETED', 'USER', id, {'user_id': id});
  }

  Future<void> setCourierActive(Json courier, bool active) async {
    final status = active ? 'ACTIVE' : 'DISABLED';
    await _saveCourierLocally({...courier, 'status': status});
    await _event('COURIER_UPDATED', 'USER', courier.str('id'), {
      'user_id': courier.str('id'),
      'status': status,
    });
  }

  Future<void> resetCourierPassword(String id, String password) async {
    await _event('COURIER_PASSWORD_RESET', 'USER', id, {
      'user_id': id,
      'password': password,
    });
    await _keepPassword(id, password);
  }

  // Palavras-passe das contas de entregador e operador, para o gestor as ver.
  // No telemóvel ficam no armazenamento seguro; noutro aparelho vêm do
  // servidor (cópia cifrada, só para o gestor).
  static const _vault = FlutterSecureStorage();
  static const _vaultKey = 'jolaju.account_passwords';

  Future<Map<String, dynamic>> _passwords() async {
    try {
      final raw = await _vault.read(key: _vaultKey);
      return raw == null ? {} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> _keepPassword(String id, String password) async {
    try {
      final all = await _passwords();
      all[id] = password;
      await _vault.write(key: _vaultKey, value: jsonEncode(all));
    } catch (_) {
      // Sem armazenamento seguro: o servidor continua a ter a cópia.
    }
  }

  /// A palavra-passe da conta: do telemóvel ou, com internet, do servidor.
  Future<String> revealPassword(String id) async {
    final local = (await _passwords())[id];
    if (local is String && local.isNotEmpty) return local;
    try {
      final body = await _api.get('/users/$id/password');
      final password = body is Map ? body['password'] as String? : null;
      if (password == null || password.isEmpty) {
        throw const ApiException(message: 'Palavra-passe indisponível.');
      }
      await _keepPassword(id, password);
      return password;
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        throw const ApiException(
          message: 'Sem ligação. Para ver esta palavra-passe é preciso internet.',
          isNetworkError: true,
        );
      }
      if (e.code == 'PASSWORD_UNKNOWN' || e.statusCode == 404) {
        throw const ApiException(
          message:
              'Esta palavra-passe foi definida antes de se poder ver. '
              'Use "Mudar palavra-passe" para definir uma nova.',
        );
      }
      rethrow;
    }
  }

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

  /// Cria ou edita uma categoria financeira: fica no telemóvel e segue
  /// pela fila.
  Future<void> saveCategory(String? id, String name, String type) async {
    final key = id ?? _uuid.v4();
    final list = [...await categories()]
      ..removeWhere((c) => c.str('id') == key);
    list.add({'id': key, 'name': name, 'type': type, 'active': true});
    await local.saveSnapshot('categories', list);
    await _event('FINANCE_CATEGORY_SAVED', 'FINANCE_CATEGORY', key, {
      'category_id': key,
      'name': name,
      'type': type,
    });
  }

  /// Mudança da palavra-passe do gestor: é feita no servidor (precisa de
  /// ligação).
  Future<void> changeMyPassword(String current, String next) async {
    await _api.post(
      '/me/password',
      body: {'currentPassword': current, 'newPassword': next},
    );
  }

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

  /// Garrafões que voltaram de clientes e estão no armazém, com o último
  /// cliente (controlo de danos); mais recentes primeiro.
  Future<List<Json>> returnedBottles() async =>
      (await local.all(bottle_))
          .where(
            (b) =>
                b['active'] != false &&
                b.str('holderType') == 'ARMAZEM' &&
                b.str('lastClientName').isNotEmpty,
          )
          .toList()
        ..sort(
          (a, b) => b.str('lastReturnedAt').compareTo(a.str('lastReturnedAt')),
        );

  /// Entrada de garrafões novos no armazém, sempre cheios. O servidor gera
  /// os códigos GAR- (precisa de ligação). Devolve os códigos criados.
  Future<List<String>> bottleStockEntry(int quantity) async {
    final created = _list(
      await _api.post(
        '/bottles/stock-entry',
        body: {
          'bottleTypeId': await _bottleTypeId(),
          'quantity': quantity,
          'physicalState': 'CHEIO',
          'reason': 'Entrada de garrafões novos',
        },
      ),
    );
    for (final b in created) {
      await local.put(bottle_, b.str('id'), b);
    }
    return [for (final b in created) b.str('code')];
  }

  /// Tipo de garrafão ativo; sem nenhum, cria o "Garrafão 20 L".
  Future<String> _bottleTypeId() async {
    for (final t in _list(await _api.get('/bottles/types'))) {
      if (t['active'] != false) return t.str('id');
    }
    final created = _map(
      await _api.post(
        '/bottles/types',
        body: {'name': 'Garrafão 20 L', 'capacityLiters': 20},
      ),
    );
    return created.str('id');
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

  Future<List<Json>> plans() async {
    final saved = await local.all(plan_);
    final hidden = await local.snapshot('deleted_plans') as List? ?? const [];
    return [
      ...saved,
      for (final d in defaultPlans)
        if (!saved.any((p) => p.str('id') == d['id']) &&
            !hidden.contains(d['id']))
          Map<String, dynamic>.from(d),
    ]..sort(
      (a, b) =>
          a.str('name').toLowerCase().compareTo(b.str('name').toLowerCase()),
    );
  }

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

  /// Todas as subscrições guardadas (lista de clientes do operador).
  Future<List<Json>> allSubscriptions() => local.all(subscription_);

  /// Subscrições do cliente guardadas no telemóvel.
  Future<List<Json>> subscriptions(String clientId) async =>
      (await local.all(subscription_))
          .where((s) => s.str('clientId') == clientId)
          .toList()
        ..sort((a, b) => a.str('startsOn').compareTo(b.str('startsOn')));

  Future<String> subscribe({
    required String clientId,
    required String planId,
    String? promotionId,
    required DateTime startsOn,
  }) async {
    final id = _uuid.v4();
    final plan =
        (await plans()).where((p) => p.str('id') == planId).firstOrNull ??
        const <String, dynamic>{};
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
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    await _event('SUBSCRIPTION_CREATED', 'SUBSCRIPTION', id, {
      'subscription_id': id,
      'client_id': clientId,
      'plan_id': planId,
      'promotion_id': promotionId,
      'starts_on': isoDay(startsOn),
    });
    return id;
  }

  /// Regista um cliente no telemóvel e envia pela fila. Devolve o id.
  Future<String> createClient({
    required String name,
    required String phone,
    required String phoneRaw,
    required String block,
    required String residenceType,
    required String building,
    String? apartment,
    required String reference,
    String source = 'PORTA_A_PORTA',
    String? customerType,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await local.put(client_, id, {
      'id': id,
      'code': '—',
      'name': name,
      'phone': phone,
      'phoneRaw': phoneRaw,
      'block': block,
      'residenceType': residenceType,
      'building': building,
      'apartment': apartment,
      'locationReference': reference,
      'status': 'ATIVO',
      'source': source,
      'customerType': customerType,
      'createdAt': now,
      'updatedAt': now,
    });
    await _event('CLIENT_CREATED', 'CLIENT', id, {
      'client_id': id,
      'name': name,
      'phone': phone,
      'phone_raw': phoneRaw,
      'block': block,
      'residence_type': residenceType,
      'building': building,
      if (apartment != null) 'apartment': apartment,
      'location_reference': reference,
      'consent_operational': true,
      'source': source,
      'status': 'ATIVO',
      if (customerType != null) 'customer_type': customerType,
    });
    return id;
  }

  /// Corrige os dados do cliente. O nome e o telefone passam também para as
  /// encomendas e entregas dele guardadas no telemóvel.
  Future<void> updateClient(
    String id, {
    required String name,
    required String phone,
    required String phoneRaw,
    required String block,
    required String residenceType,
    required String building,
    String? apartment,
    required String reference,
    String? notes,
    String? customerType,
  }) async {
    final taken = (await local.all(client_)).any(
      (c) =>
          c.str('id') != id &&
          c['deletedAt'] == null &&
          c.str('phone') == phone,
    );
    if (taken) {
      throw ApiException(message: 'Já existe outro cliente com este telefone.');
    }
    await local.merge(client_, id, {
      'name': name,
      'phone': phone,
      'phoneRaw': phoneRaw,
      'block': block,
      'residenceType': residenceType,
      'building': building,
      'apartment': apartment,
      'locationReference': reference,
      'notes': notes,
      'customerType': ?customerType,
    });
    for (final type in [order_, delivery_]) {
      for (final item in await local.all(type)) {
        if (item.str('clientId') == id) {
          await local.merge(type, item.str('id'), {
            'clientName': name,
            'clientPhone': phone,
          });
        }
      }
    }
    await _event('CLIENT_UPDATED', 'CLIENT', id, {
      'client_id': id,
      'name': name,
      'phone': phone,
      'phone_raw': phoneRaw,
      'block': block,
      'residence_type': residenceType,
      'building': building,
      'apartment': apartment,
      'location_reference': reference,
      'notes': notes,
      'customer_type': ?customerType,
    });
  }

  /// Apaga o cliente. As encomendas, entregas e pagamentos dele ficam (e
  /// podem ser apagados um a um).
  Future<void> deleteClient(String id) async {
    // O que estava por fazer deixa de existir (o servidor faz o mesmo); o
    // que já foi feito fica no histórico.
    for (final d in await local.all(delivery_)) {
      if (d.str('clientId') == id && isOpen(d)) {
        await local.remove(delivery_, d.str('id'));
      }
    }
    for (final o in await local.all(order_)) {
      if (o.str('clientId') == id && o.str('status') != 'CONCLUIDA') {
        await local.remove(order_, o.str('id'));
      }
    }
    await local.remove(client_, id);
    await _event('CLIENT_DELETED', 'CLIENT', id, {'client_id': id});
  }

  // ----------------------------------------------- Encomendas: alterar/apagar

  /// Corrige a encomenda; a data só muda se a entrega ainda estiver por fazer.
  Future<void> updateOrder(
    String orderId, {
    required int bottlesFull,
    required int bottlesEmpty,
    required double totalAmount,
    required String description,
    String? notes,
    DateTime? scheduledAt,
  }) async {
    final order = await local.get(order_, orderId) ?? <String, dynamic>{};
    final items = [
      for (final it in (order['items'] as List? ?? const []))
        if (it is Map) Map<String, dynamic>.from(it),
    ];
    if (items.isNotEmpty) {
      items[0] = {
        ...items[0],
        'quantity': bottlesFull,
        'description': description,
        'lineTotal': totalAmount,
      };
    }
    await local.merge(order_, orderId, {
      'totalAmount': totalAmount,
      'notes': notes,
      'items': items,
    });
    for (final d in await local.all(delivery_)) {
      if (d.str('orderId') != orderId) continue;
      final open = const {'PENDENTE', 'REMARCADA'}.contains(d.str('status'));
      if (open && scheduledAt != null) {
        await local.merge(delivery_, d.str('id'), {
          'scheduledFor': scheduledAt.toUtc().toIso8601String(),
          'rescheduledFor': null,
        });
      }
    }
    await _event('ORDER_UPDATED', 'ORDER', orderId, {
      'order_id': orderId,
      'bottles_full': bottlesFull,
      'bottles_empty': bottlesEmpty,
      'total_amount': totalAmount,
      'description': description,
      'notes': notes,
      if (scheduledAt != null)
        'scheduled_at': scheduledAt.toUtc().toIso8601String(),
    });
  }

  /// Apaga a encomenda e a entrega dela. Os pagamentos ficam nas finanças.
  Future<void> deleteOrder(String orderId) async {
    for (final d in await local.all(delivery_)) {
      if (d.str('orderId') == orderId)
        await local.remove(delivery_, d.str('id'));
    }
    await local.remove(order_, orderId);
    await _event('ORDER_DELETED', 'ORDER', orderId, {'order_id': orderId});
  }

  // ------------------------------------------------ Finanças: alterar/apagar

  Future<void> updateMovement(
    String id, {
    required double amount,
    required String category,
    required String description,
    required String paymentMethod,
    String? reference,
  }) async {
    await local.merge(movement_, id, {
      'amount': amount,
      'category': category,
      'description': description,
      'paymentMethod': paymentMethod,
      'reference': reference,
    });
    await _event('FINANCE_MOVEMENT_UPDATED', 'FINANCE_MOVEMENT', id, {
      'movement_id': id,
      'amount': amount,
      'category': category,
      'description': description,
      'payment_method': paymentMethod,
      'reference': reference,
    });
  }

  Future<void> deleteMovement(String id) async {
    await local.remove(movement_, id);
    await _event('FINANCE_MOVEMENT_DELETED', 'FINANCE_MOVEMENT', id, {
      'movement_id': id,
    });
  }

  /// Corrige a conta a pagar (nome, beneficiário, valor e vencimento da
  /// prestação em aberto).
  Future<void> updatePayable(
    String payableId, {
    String? occurrenceId,
    required String name,
    required String payee,
    required double amount,
    required DateTime dueDate,
  }) async {
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final day =
        '${due.year.toString().padLeft(4, '0')}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}';
    final list = <Json>[];
    for (final o in await openOccurrences()) {
      final occ = Map<String, dynamic>.from(
        o['occurrence'] as Map? ?? const {},
      );
      if (occ.str('payableId') != payableId) {
        list.add(o);
        continue;
      }
      // O nome muda em todos os vencimentos; valor e data só no editado.
      final edited = occ.str('id') == occurrenceId;
      list.add({
        ...o,
        'payableName': name,
        'payee': payee,
        'occurrence': edited
            ? {
                ...occ,
                'expectedAmount': amount,
                'confirmedAmount': null,
                'dueDate': day,
              }
            : occ,
      });
    }
    await local.saveSnapshot('occurrences', list);
    await _event('PAYABLE_UPDATED', 'PAYABLE', payableId, {
      'payable_id': payableId,
      'occurrence_id': ?occurrenceId,
      'name': name,
      'payee': payee,
      'estimated_amount': amount,
      'due_date': DateTime.utc(due.year, due.month, due.day).toIso8601String(),
    });
  }

  /// Apaga a conta a pagar. Os pagamentos já feitos ficam nos movimentos.
  Future<void> deletePayable(String payableId) async {
    final list = [
      for (final o in await openOccurrences())
        if (Map<String, dynamic>.from(o['occurrence'] as Map? ?? const {})
                .str('payableId') !=
            payableId)
          o,
    ];
    await local.saveSnapshot('occurrences', list);
    await _event('PAYABLE_DELETED', 'PAYABLE', payableId, {
      'payable_id': payableId,
    });
  }

  Future<void> deleteCategory(String id) async {
    final list = [...await categories()]..removeWhere((c) => c.str('id') == id);
    await local.saveSnapshot('categories', list);
    await _event('FINANCE_CATEGORY_DELETED', 'FINANCE_CATEGORY', id, {
      'category_id': id,
    });
  }

  // ---------------------------------------------- Garrafões: alterar/apagar

  Future<void> updateBottle(
    String id, {
    required String code,
    required String condition,
  }) async {
    final clean = code.trim().toUpperCase();
    final taken = (await local.all(bottle_)).any(
      (b) =>
          b.str('id') != id &&
          b['deletedAt'] == null &&
          b.str('code').toUpperCase() == clean,
    );
    if (taken) {
      throw ApiException(message: 'Já existe outro garrafão com este código.');
    }
    await local.merge(bottle_, id, {'code': clean, 'condition': condition});
    await _event('BOTTLE_UPDATED', 'BOTTLE', id, {
      'bottle_id': id,
      'code': clean,
      'condition': condition,
    });
  }

  Future<void> deleteBottle(String id) async {
    await local.remove(bottle_, id);
    await _event('BOTTLE_DELETED', 'BOTTLE', id, {'bottle_id': id});
  }

  /// Todos os garrafões não apagados, por código.
  Future<List<Json>> allBottles() async =>
      (await local.all(bottle_)).where((b) => b['deletedAt'] == null).toList()
        ..sort((a, b) => a.str('code').compareTo(b.str('code')));

  // ------------------------------- Planos, promoções e subscrições: apagar

  Future<void> deletePlan(String id) async {
    await local.remove(plan_, id);
    final hidden = [
      ...(await local.snapshot('deleted_plans') as List? ?? []),
      id,
    ];
    await local.saveSnapshot('deleted_plans', hidden);
    await _event('PLAN_DELETED', 'PLAN', id, {'plan_id': id});
  }

  Future<void> deletePromotion(String id) async {
    await local.remove(promotion_, id);
    await _event('PROMOTION_DELETED', 'PROMOTION', id, {'promotion_id': id});
  }

  /// O servidor termina a subscrição antes de a apagar, se estiver ativa.
  Future<void> deleteSubscription(String id) async {
    await local.remove(subscription_, id);
    await _event('SUBSCRIPTION_DELETED', 'SUBSCRIPTION', id, {
      'subscription_id': id,
    });
  }

  // --------------------------------------------------------------------- SMS

  /// Clientes com telefone: todos os não inativos, ou só os de uma quadra.
  Future<List<Json>> smsClients({String? block}) async {
    final list =
        (await local.all(client_)).where((c) {
          if (c.str('status') == 'INATIVO' || c.str('phone').isEmpty) {
            return false;
          }
          return block == null || c.str('block') == block;
        }).toList()..sort(
          (a, b) => a
              .str('name')
              .toLowerCase()
              .compareTo(b.str('name').toLowerCase()),
        );
    return list;
  }

  /// Um SMS por cliente: fica no telemóvel e segue pela fila; o servidor
  /// envia pela MIMO quando se sincroniza. Devolve quantos ficaram na fila.
  Future<int> queueSms(List<Json> clients, String text) async {
    final body = text.trim();
    if (body.isEmpty || clients.isEmpty) return 0;
    final now = DateTime.now().toUtc().toIso8601String();
    for (final c in clients) {
      final id = _uuid.v4();
      await local.put(sms_, id, {
        'id': id,
        'clientId': c.str('id'),
        'phone': c.str('phone'),
        'text': body,
        'status': 'PENDENTE',
        'createdAt': now,
      });
      await _event('SMS_QUEUED', 'SMS', id, {
        'sms_id': id,
        if (c.str('id').isNotEmpty) 'client_id': c.str('id'),
        'phone': c.str('phone'),
        'text': body,
      });
    }
    return clients.length;
  }

  /// SMS enviados, mais recentes primeiro, com o nome do cliente.
  Future<List<Json>> smsHistory() async {
    final names = {
      for (final c in await local.all(client_)) c.str('id'): c.str('name'),
    };
    return (await local.all(sms_))
        .map((m) => {...m, 'clientName': names[m.str('clientId')]})
        .toList()
      ..sort((a, b) => b.str('createdAt').compareTo(a.str('createdAt')));
  }

  // ------------------------------------------------------------ Venda rápida

  /// Produtos da venda rápida: ids fixos (os mesmos em todos os aparelhos);
  /// o preço é o da gestão, ou o inicial.
  static const quickProducts = [
    ('00000000-0000-4000-8000-000000000005', '5 L', 150.0),
    ('00000000-0000-4000-8000-000000000006', '6 L', 200.0),
    ('00000000-0000-4000-8000-000000000010', '10 L', 450.0),
    ('00000000-0000-4000-8000-000000000020', '20 L', 900.0),
  ];

  static const quickCategory = 'Venda rápida';

  Future<Map<String, double>> quickPrices() async {
    final saved = {
      for (final p in _list(await local.snapshot('products')))
        p.str('id'): p.amount('unitPrice'),
    };
    return {
      for (final (id, _, price) in quickProducts)
        id: (saved[id] ?? 0) > 0 ? saved[id]! : price,
    };
  }

  /// A gestão altera o preço de um produto da venda rápida.
  Future<void> saveQuickPrice(String id, String label, double price) async {
    final list = [
      for (final p in _list(await local.snapshot('products')))
        if (p.str('id') != id) p,
      {
        'id': id,
        'name': 'Água $label (venda rápida)',
        'sizeLabel': label,
        'unitPrice': price,
        'active': true,
      },
    ];
    await local.saveSnapshot('products', list);
    await _event('PRODUCT_SAVED', 'PRODUCT', id, {
      'product_id': id,
      'name': 'Água $label (venda rápida)',
      'size_label': label,
      'unit_price': price,
      'active': true,
    });
  }

  /// Venda confirmada: entrada no financeiro (no telemóvel e pela fila).
  /// [price] é o preço de um bidão; o movimento leva o total.
  Future<void> recordQuickSale(
    String label,
    double unitPrice,
    int quantity, {
    String paymentMethod = 'DINHEIRO',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final price = unitPrice * quantity;
    final description =
        'Venda rápida · $label${quantity > 1 ? ' × $quantity' : ''}';
    await local.put(movement_, id, {
      'id': id,
      'movementType': 'ENTRADA',
      'amount': price,
      'occurredAt': now,
      'category': quickCategory,
      'description': description,
      'paymentMethod': paymentMethod,
      'createdAt': now,
    });
    await _event('FINANCE_MOVEMENT_RECORDED', 'FINANCIAL_MOVEMENT', id, {
      'movement_id': id,
      'movement_type': 'ENTRADA',
      'amount': price,
      'category': quickCategory,
      'description': description,
      'payment_method': paymentMethod,
      'occurred_at': now,
      'created_offline': true,
    });
  }

  /// Total e quantidades das vendas rápidas de hoje.
  Future<(double, int, Map<String, int>)> quickSalesToday() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    var total = 0.0, count = 0;
    final bySize = <String, int>{};
    for (final m in await local.all(movement_)) {
      if (!m.str('description').startsWith('Venda rápida · ')) continue;
      final at = m.date('occurredAt');
      if (at == null || at.isBefore(start)) continue;
      total += m.amount('amount');
      count++;
      final bits = m.str('description').split('· ').last.split(' × ');
      final label = bits.first;
      final qty = bits.length > 1 ? int.tryParse(bits[1]) ?? 1 : 1;
      bySize[label] = (bySize[label] ?? 0) + qty;
    }
    return (total, count, bySize);
  }

  /// Dinheiro recebido numa venda (entrada no financeiro).
  Future<void> recordPayment({
    required String clientId,
    required double amount,
    required String method,
    required String description,
    String category = 'Venda de subscrição',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await local.put(movement_, id, {
      'id': id,
      'movementType': 'ENTRADA',
      'amount': amount,
      'occurredAt': now,
      'category': category,
      'description': description,
      'paymentMethod': method,
      'clientId': clientId,
      'createdAt': now,
    });
    await _event('FINANCE_MOVEMENT_RECORDED', 'FINANCIAL_MOVEMENT', id, {
      'movement_id': id,
      'movement_type': 'ENTRADA',
      'amount': amount,
      'category': category,
      'description': description,
      'payment_method': method,
      'client_id': clientId,
      'occurred_at': now,
      'created_offline': true,
    });
  }

  /// Clientes e subscrições criados hoje neste telemóvel (lista do operador).
  Future<List<Json>> todaySubscriptions() async {
    final today = isoDay(DateTime.now());
    return [
      for (final s in await local.all(subscription_))
        if ((s.date('createdAt') ?? DateTime(2000))
            .toLocal()
            .toString()
            .startsWith(today))
          s,
    ];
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
      'products': () async => _list(await _api.get('/products')),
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
