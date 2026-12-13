import '../../core/api/api_client.dart';

/// Leituras e ações diretas da API usadas pela gestão em Android.
///
/// As respostas ficam como mapas JSON (os mesmos DTOs da API, em camelCase):
/// os ecrãs só apresentam, não há projeção local a manter em sincronia.
/// As escritas que têm de funcionar sem rede passam pela outbox
/// ([OutboxSync]); aqui ficam só as que exigem resposta imediata do servidor.
class GestaoApi {
  GestaoApi(this._api);

  final ApiClient _api;

  // ----------------------------------------------------------------- Clientes

  Future<List<Json>> clients({String? query, String? status}) async =>
      _content(await _api.get('/clients', query: {
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        if (status != null) 'status': status,
        'size': '100',
        'sort': 'createdAt,desc',
      }));

  Future<Json> client(String id) async => _map(await _api.get('/clients/$id'));

  Future<Json> checkPhone(String phone) async =>
      _map(await _api.get('/clients/check-phone', query: {'phone': phone}));

  // --------------------------------------------------------------- Encomendas

  Future<List<Json>> orders({String? status}) async =>
      _content(await _api.get('/orders', query: {
        if (status != null) 'status': status,
        'size': '100',
        'sort': 'createdAt,desc',
      }));

  // ----------------------------------------------------------------- Entregas

  Future<List<Json>> deliveries({
    DateTime? from,
    DateTime? to,
    String? status,
  }) async =>
      _content(await _api.get('/deliveries', query: {
        if (from != null) 'dateFrom': from.toUtc().toIso8601String(),
        if (to != null) 'dateTo': to.toUtc().toIso8601String(),
        if (status != null) 'status': status,
        'size': '200',
        'sort': 'scheduledFor,asc',
      }));

  Future<Json> delivery(String id) async => _map(await _api.get('/deliveries/$id'));

  Future<void> cancelDelivery(String id, String reason) async {
    await _api.post('/deliveries/$id/cancel', body: {'reason': reason});
  }

  // ------------------------------------------------------------- Utilizadores

  Future<List<Json>> couriers() async {
    final data = await _api.get('/users', query: {'role': 'COURIER'});
    return [
      if (data is List)
        for (final u in data)
          if (u is Map && u['status'] == 'ACTIVE') Map<String, dynamic>.from(u),
    ];
  }

  // --------------------------------------------------------------- Financeiro

  Future<Json> financeSummary(DateTime from, DateTime to) async =>
      _map(await _api.get('/finance/summary', query: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
      }));

  Future<List<Json>> movements({int size = 50}) async =>
      _content(await _api.get('/finance/movements', query: {
        'size': '$size',
        'sort': 'occurredAt,desc',
      }));

  Future<List<Json>> categories() async {
    final data = await _api.get('/finance/categories', query: {'active': 'true'});
    return [
      if (data is List)
        for (final c in data)
          if (c is Map) Map<String, dynamic>.from(c),
    ];
  }

  /// Prestações em aberto de todas as contas, por vencimento.
  Future<List<Json>> openOccurrences() async {
    final data = await _api.get('/finance/payable-occurrences');
    return [
      if (data is List)
        for (final o in data)
          if (o is Map) Map<String, dynamic>.from(o),
    ];
  }

  Future<void> payOccurrence(
    String occurrenceId, {
    required double amount,
    required String method,
    String? reference,
  }) async {
    await _api.post('/finance/payable-occurrences/$occurrenceId/pay', body: {
      'amount': amount,
      'paymentMethod': method,
      if (reference != null && reference.trim().isNotEmpty) 'reference': reference.trim(),
    });
  }

  // ---------------------------------------------------------------- Garrafões

  Future<List<Json>> bottleBalances() async {
    final data = await _api.get('/bottles/balances');
    return [
      if (data is List)
        for (final b in data)
          if (b is Map) Map<String, dynamic>.from(b),
    ];
  }

  /// Garrafões individuais de um detentor (ex.: em nome de um cliente).
  Future<List<Json>> bottlesOf(String holderType, {String? holderId, int size = 50}) async =>
      _content(await _api.get('/bottles', query: {
        'holderType': holderType,
        if (holderId != null) 'holderId': holderId,
        'size': '$size',
        'sort': 'code,asc',
      }));

  /// Ajuste aprovado pela gestão (atribuir ou retirar um garrafão).
  Future<void> adjustBottle({
    required String bottleId,
    required String toState,
    required String toHolderType,
    String? toHolderId,
    required String reason,
  }) async {
    await _api.post('/bottles/move', body: {
      'bottleIds': [bottleId],
      'movementType': 'ADJUSTMENT',
      'toState': toState,
      'toHolderType': toHolderType,
      if (toHolderId != null) 'toHolderId': toHolderId,
      'reason': reason,
    });
  }

  Future<void> changeClientStatus(String id, String status, {String? reason}) async {
    await _api.patch('/clients/$id/status', body: {
      'status': status,
      if (reason != null) 'reason': reason,
    });
  }

  // ------------------------------------------- Planos, promoções, subscrições

  Future<List<Json>> plans() async => _list(await _api.get('/plans'));

  Future<void> savePlan(String? id, Json body) async {
    id == null ? await _api.post('/plans', body: body) : await _api.put('/plans/$id', body: body);
  }

  Future<List<Json>> promotions() async => _list(await _api.get('/promotions'));

  Future<void> savePromotion(String? id, Json body) async {
    id == null
        ? await _api.post('/promotions', body: body)
        : await _api.put('/promotions/$id', body: body);
  }

  Future<List<Json>> subscriptions(String clientId) async =>
      _list(await _api.get('/subscriptions', query: {'clientId': clientId}));

  Future<void> subscribe({
    required String clientId,
    required String planId,
    String? promotionId,
    required DateTime startsOn,
  }) async {
    await _api.post('/subscriptions', body: {
      'clientId': clientId,
      'planId': planId,
      if (promotionId != null) 'promotionId': promotionId,
      'startsOn': isoDay(startsOn),
    });
  }

  Future<void> endSubscription(String id, String reason) async {
    await _api.post('/subscriptions/$id/end', body: {'reason': reason});
  }

  Future<void> extraDelivery(String id, DateTime date, int bottles) async {
    await _api.post('/subscriptions/$id/extra', body: {'date': isoDay(date), 'bottles': bottles});
  }

  static String isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------ Sincronização

  Future<List<Json>> push(String deviceId, List<Map<String, Object?>> events) async {
    final data = _map(await _api.post('/sync/push', body: {
      'device_id': deviceId,
      'events': events,
    }));
    return [
      for (final r in (data['results'] as List? ?? const []))
        if (r is Map) Map<String, dynamic>.from(r),
    ];
  }

  // -------------------------------------------------------------- Auxiliares

  static Json _map(Object? data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  static List<Json> _list(Object? data) => [
        if (data is List)
          for (final item in data)
            if (item is Map) Map<String, dynamic>.from(item),
      ];

  static List<Json> _content(Object? data) {
    final page = _map(data);
    return [
      for (final item in (page['content'] as List? ?? const []))
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }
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
