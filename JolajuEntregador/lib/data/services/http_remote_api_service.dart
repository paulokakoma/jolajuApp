import 'package:dio/dio.dart';

import '../models/delivery.dart';
import '../models/driver.dart';
import 'local_storage_service.dart';
import 'remote_api_service.dart';

/// Ligação real à API Jolaju (`/api/v1`).
///
/// - Login com JWT; os tokens ficam no SQLite local para a sessão sobreviver
///   a reinícios (incluindo a entrada por biometria). O access token é
///   renovado automaticamente com o refresh token.
/// - As entregas vêm de `GET /deliveries` (o servidor devolve só as do
///   entregador autenticado), completadas com a encomenda e o cliente.
/// - As ações do entregador são enviadas pelos mesmos endpoints que a gestão
///   usa (`start`, `complete`, `fail`, `reschedule`), por isso aparecem na
///   gestão na sincronização seguinte — e o pagamento recebido vira uma
///   entrada no financeiro.
class HttpRemoteApiService implements RemoteApiService {
  HttpRemoteApiService({
    required String baseUrl,
    required LocalStorageService storage,
    this.deviceId = 'entregador-android',
  }) : _storage = storage,
       _dio = Dio(
         BaseOptions(
           baseUrl: '${_normalize(baseUrl)}/api/v1',
           // Um servidor a acordar pode levar ~1 minuto.
           connectTimeout: const Duration(seconds: 10),
           receiveTimeout: const Duration(seconds: 20),
           contentType: 'application/json',
         ),
       ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _accessToken();
          if (token != null && options.extra['noAuth'] != true) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          options.headers['X-Device-Id'] = deviceId;
          handler.next(options);
        },
        onError: (error, handler) async {
          final retried = error.requestOptions.extra['retried'] == true;
          if (error.response?.statusCode == 401 &&
              !retried &&
              error.requestOptions.extra['noAuth'] != true &&
              await _refresh()) {
            final options = error.requestOptions..extra['retried'] = true;
            try {
              return handler.resolve(await _dio.fetch(options));
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final LocalStorageService _storage;
  final String deviceId;

  static const _accessKey = 'api.access_token';
  static const _refreshKey = 'api.refresh_token';
  static const _ownerKey = 'api.token_owner';

  String? _cachedAccess;

  // ------------------------------------------------------------------ Sessão

  @override
  Future<Driver> login({required String nome, required String senha}) async {
    try {
      final response = await _dio.post(
        '/auth/login',
        data: {
          'username': nome.trim(),
          'password': senha,
          'deviceId': deviceId,
        },
        options: Options(extra: {'noAuth': true}),
      );
      final data = _map(response.data);
      final user = _map(data['user']);
      final roles = {
        for (final r in (user['roles'] as List? ?? const [])) r.toString(),
      };
      if (!roles.contains('COURIER')) {
        throw AuthException(
          'Esta conta não tem o perfil Entregador. Peça à gestão para o ativar.',
        );
      }
      await _saveTokens(
        data['accessToken']?.toString(),
        data['refreshToken']?.toString(),
      );
      await _storage.writeValue(_ownerKey, user['id']?.toString() ?? '');
      return Driver(
        id: user['id']?.toString() ?? '',
        nome: user['fullName']?.toString() ?? nome,
        username: user['username']?.toString() ?? nome,
        telefone: '',
        zona: 'Jolaju',
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        throw AuthException('Nome de utilizador ou senha incorretos.');
      }
      if (error.response == null || (error.response!.statusCode ?? 0) >= 500) {
        throw OfflineAuthException('Sem ligação ao servidor.');
      }
      throw AuthException(
        _message(error) ?? 'Não foi possível iniciar sessão.',
      );
    }
  }

  @override
  Future<void> logout() async {
    final refresh = await _storage.readValue(_refreshKey);
    if (refresh != null) {
      try {
        await _dio.post(
          '/auth/logout',
          data: {'refreshToken': refresh},
          options: Options(extra: {'noAuth': true}),
        );
      } on DioException {
        // Sem rede: as credenciais locais são apagadas na mesma.
      }
    }
    await clearSession();
  }

  @override
  Future<String?> sessionOwner() => _storage.readValue(_ownerKey);

  @override
  Future<void> clearSession() async {
    _cachedAccess = null;
    await _storage.deleteValue(_accessKey);
    await _storage.deleteValue(_refreshKey);
    await _storage.deleteValue(_ownerKey);
  }

  Future<String?> _accessToken() async =>
      _cachedAccess ??= await _storage.readValue(_accessKey);

  Future<void> _saveTokens(String? access, String? refresh) async {
    if (access == null || refresh == null) return;
    _cachedAccess = access;
    await _storage.writeValue(_accessKey, access);
    await _storage.writeValue(_refreshKey, refresh);
  }

  Future<bool>? _refreshing;

  Future<bool> _refresh() => _refreshing ??= _doRefresh().whenComplete(() {
    _refreshing = null;
  });

  Future<bool> _doRefresh() async {
    final refresh = await _storage.readValue(_refreshKey);
    if (refresh == null) return false;
    try {
      final response = await _dio.post(
        '/auth/refresh',
        data: {'refreshToken': refresh, 'deviceId': deviceId},
        options: Options(extra: {'noAuth': true}),
      );
      final data = _map(response.data);
      await _saveTokens(
        data['accessToken']?.toString(),
        data['refreshToken']?.toString(),
      );
      return true;
    } on DioException {
      return false;
    }
  }

  // ---------------------------------------------------------------- Entregas

  @override
  Future<List<Delivery>> fetchDeliveries({
    required String driverId,
    required int syncCycle,
  }) async {
    // O servidor devolve sempre as pendentes (mesmo expiradas) e o
    // histórico dos últimos 15 dias.
    final from = DateTime.now().toUtc().subtract(const Duration(days: 15));
    final page = _map(
      (await _get(
        '/deliveries',
        query: {
          'dateFrom': from.toIso8601String(),
          'size': 200,
          'sort': 'scheduledFor,asc',
        },
      )).data,
    );
    final deliveries = [
      for (final item in (page['content'] as List? ?? const []))
        if (item is Map) Map<String, dynamic>.from(item),
    ];

    final orders = <String, Map<String, dynamic>>{};
    final clients = <String, Map<String, dynamic>>{};
    final bottles = <String, List<String>>{};
    final result = <Delivery>[];

    for (final d in deliveries) {
      final orderId = d['orderId']?.toString();
      if (orderId == null) continue;
      final order = orders[orderId] ??= _map(
        (await _get('/orders/$orderId')).data,
      );
      final clientId = order['clientId']?.toString();
      if (clientId == null) continue;
      final client = clients[clientId] ??= _map(
        (await _get('/clients/$clientId')).data,
      );
      final codes = bottles[clientId] ??= await _clientBottleCodes(clientId);
      result.add(_toDelivery(d, order, client, codes));
    }
    return result;
  }

  Future<List<String>> _clientBottleCodes(String clientId) async {
    try {
      final page = _map(
        (await _get(
          '/bottles',
          query: {'holderType': 'CLIENTE', 'holderId': clientId, 'size': 50},
        )).data,
      );
      return [
        for (final b in (page['content'] as List? ?? const []))
          if (b is Map && b['code'] != null) b['code'].toString(),
      ];
    } on DioException {
      return const [];
    }
  }

  Delivery _toDelivery(
    Map<String, dynamic> d,
    Map<String, dynamic> order,
    Map<String, dynamic> client,
    List<String> clientBottles,
  ) {
    final residence = client['residenceType']?.toString();
    final apartment = residence == 'APARTAMENTO' || residence == 'PREDIO';
    final items = [
      for (final i in (order['items'] as List? ?? const []))
        if (i is Map) '${i['quantity']}× ${i['description'] ?? 'Garrafão'}',
    ];
    final status = switch (d['status']?.toString()) {
      'CONCLUIDA' || 'PARCIAL' => DeliveryStatus.entregue,
      'FALHADA' || 'CANCELADA' => DeliveryStatus.naoRealizada,
      _ => DeliveryStatus.pendente,
    };
    final notes = [
      order['notes']?.toString(),
      d['notes']?.toString(),
      client['locationReference']?.toString(),
    ].whereType<String>().where((s) => s.trim().isNotEmpty).toSet().join(' · ');

    return Delivery(
      id: d['id'].toString(),
      codigo: d['code']?.toString() ?? '',
      nomeCliente: client['name']?.toString() ?? 'Cliente',
      telefone: client['phone']?.toString() ?? '',
      tipoMorada: apartment
          ? TipoMorada.predio
          : residence == 'DUPLEX'
          ? TipoMorada.duplex
          : TipoMorada.moradiaSimplex,
      quadra: client['block']?.toString() ?? '-',
      predio: apartment ? client['building']?.toString() : null,
      apartamento: apartment ? client['apartment']?.toString() : null,
      numeroCasa: apartment ? null : client['building']?.toString(),
      galaoAtual: clientBottles.isEmpty ? '' : clientBottles.first,
      galaoReceber: '',
      galaoesRegistados: clientBottles,
      status: status,
      observacoes: notes.isEmpty ? null : notes,
      motivoNaoRealizacao: status == DeliveryStatus.naoRealizada
          ? d['failureReason']?.toString()
          : null,
      dataAgendada: DateTime.tryParse(
        (d['rescheduledFor'] ?? d['scheduledFor'])?.toString() ?? '',
      )?.toLocal(),
      remarcada: d['rescheduledFor'] != null,
      qtdGarrafoes: _bottleCount(order),
      atualizadoEm: DateTime.tryParse(d['updatedAt']?.toString() ?? '')
          ?.toLocal(),
      descricao: items.join(', '),
      valorTotal: (order['totalAmount'] as num?)?.toDouble() ?? 0,
      customerType: client['customerType']?.toString(),
      isSynced: true,
    );
  }

  // ------------------------------------------------------------------- Envio

  @override
  Future<Set<String>> pushDeliveryUpdates(List<Delivery> updates) async {
    final done = <String>{};
    for (final local in updates) {
      try {
        final current = _map((await _get('/deliveries/${local.id}')).data);
        final status = current['status']?.toString();
        final closed =
            status == 'CONCLUIDA' ||
            status == 'PARCIAL' ||
            status == 'CANCELADA';
        if (closed) {
          // A gestão (ou outra sincronização) já fechou a entrega: o estado
          // do servidor prevalece na próxima leitura.
          done.add(local.id);
          continue;
        }
        switch (local.status) {
          case DeliveryStatus.entregue:
            await _complete(local, current);
          case DeliveryStatus.naoRealizada:
            if (status != 'FALHADA') {
              await _post('/deliveries/${local.id}/fail', {
                'reason':
                    (local.motivoNaoRealizacao?.trim().isNotEmpty ?? false)
                    ? local.motivoNaoRealizacao!.trim()
                    : 'Não realizada',
              });
            }
          case DeliveryStatus.pendente:
            final date = local.dataAgendada;
            if (date != null) {
              await _post('/deliveries/${local.id}/reschedule', {
                'scheduledFor': DateTime(
                  date.year,
                  date.month,
                  date.day,
                  9,
                ).toUtc().toIso8601String(),
                'reason': 'Remarcada pelo entregador',
              });
            }
        }
        done.add(local.id);
      } on DioException catch (error) {
        final code = error.response?.statusCode;
        if (code == null || code >= 500 || code == 401) {
          // Sem rede / servidor em baixo / sessão: tenta na próxima vez.
          rethrow;
        }
        // Erro de negócio (400/404/409): o servidor recusou; o estado dele
        // prevalece e a alteração local é descartada na próxima leitura.
        done.add(local.id);
      }
    }
    return done;
  }

  Future<void> _complete(Delivery local, Map<String, dynamic> current) async {
    final status = current['status']?.toString();
    if (status == 'PENDENTE' || status == 'REMARCADA') {
      await _post('/deliveries/${local.id}/start', const {});
    }
    final collected = <String>[];
    for (final code in local.galaoesVaziosRecolhidos) {
      final id = await _bottleIdByCode(code);
      if (id != null) collected.add(id);
    }
    // Garrafões cheios entregues (GAR-<número>, um por garrafão): saem do
    // armazém direto para o nome do cliente (o entregador é externo, nunca
    // fica com garrafões). Os que não estão cheios no armazém ficam nas
    // notas, para a gestão corrigir, sem bloquear a conclusão da entrega.
    final deliveredIds = <String>[];
    final notMoved = <String>[];
    for (final code in local.codigosEntregues) {
      final bottle = await _bottleByCode(code);
      final id =
          bottle != null &&
              (bottle['holderType'] == 'ARMAZEM' ||
                  bottle['holderType'] == 'ENTREGADOR') &&
              bottle['physicalState'] == 'CHEIO'
          ? bottle['id']?.toString()
          : null;
      if (id == null) {
        notMoved.add(code);
      } else {
        deliveredIds.add(id);
      }
    }
    final notes = [
      if (local.observacoes?.trim().isNotEmpty ?? false)
        local.observacoes!.trim(),
      if (notMoved.isNotEmpty)
        '${notMoved.length == 1 ? 'Garrafão entregue' : 'Garrafões entregues'}: '
            '${notMoved.join(', ')} (não estava${notMoved.length == 1 ? '' : 'm'} cheio${notMoved.length == 1 ? '' : 's'} no armazém)',
    ].join(' · ');
    await _post('/deliveries/${local.id}/complete', {
      'items': [
        for (final item in (current['items'] as List? ?? const []))
          if (item is Map)
            {
              'deliveryItemId': item['id'],
              'quantityDelivered': item['quantityOrdered'],
            },
      ],
      if (deliveredIds.isNotEmpty) 'deliveredBottleIds': deliveredIds,
      if (collected.isNotEmpty) 'collectedEmptyBottleIds': collected,
      if (notes.isNotEmpty) 'notes': notes,
      // Encomendas sem contrato são pagas ao registar; o entregador não cobra.
    });
  }

  /// Garrafões da encomenda: soma das quantidades dos itens (pelo menos 1).
  static int _bottleCount(Map order) {
    var total = 0;
    for (final i in (order['items'] as List? ?? const [])) {
      if (i is Map) total += (i['quantity'] as num?)?.toInt() ?? 0;
    }
    return total < 1 ? 1 : total;
  }

  Future<Map<String, dynamic>?> _bottleByCode(String code) async {
    try {
      final page = _map(
        (await _get('/bottles', query: {'code': code, 'size': 1})).data,
      );
      final content = page['content'] as List? ?? const [];
      return content.isEmpty ? null : _map(content.first);
    } on DioException {
      return null;
    }
  }

  Future<String?> _bottleIdByCode(String code) async {
    try {
      final page = _map(
        (await _get('/bottles', query: {'code': code, 'size': 1})).data,
      );
      final content = page['content'] as List? ?? const [];
      return content.isEmpty ? null : (content.first as Map)['id']?.toString();
    } on DioException {
      return null;
    }
  }

  // --------------------------------------------------------------- Auxiliares

  Future<Response<dynamic>> _get(String path, {Map<String, dynamic>? query}) =>
      _dio.get(path, queryParameters: query);

  Future<Response<dynamic>> _post(String path, Map<String, dynamic> body) =>
      _dio.post(path, data: body);

  static Map<String, dynamic> _map(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  static String? _message(DioException error) {
    final data = error.response?.data;
    return data is Map ? data['message']?.toString() : null;
  }

  static String _normalize(String url) {
    var value = url.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.endsWith('/api/v1')) value = value.substring(0, value.length - 7);
    return value;
  }
}
