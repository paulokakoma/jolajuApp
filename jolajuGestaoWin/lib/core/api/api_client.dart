import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../../data/models/auth_session.dart';
import '../../data/models/managed_user.dart';
import '../../data/models/client.dart';
import 'api_error.dart';

typedef SessionRefreshed = Future<void> Function(AuthSession session);

class PageResult<T> {
  const PageResult({
    required this.content,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.totalPages,
  });

  final List<T> content;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;
}

class ApiPhoneCheck {
  const ApiPhoneCheck({
    required this.normalizedPhone,
    required this.exists,
    this.clientId,
    this.clientCode,
    this.clientName,
    this.clientStatus,
  });

  final String normalizedPhone;
  final bool exists;
  final String? clientId;
  final String? clientCode;
  final String? clientName;
  final String? clientStatus;

  factory ApiPhoneCheck.fromJson(Map<String, dynamic> json) {
    return ApiPhoneCheck(
      normalizedPhone: json['normalizedPhone']?.toString() ?? '',
      exists: json['exists'] == true,
      clientId: json['clientId']?.toString(),
      clientCode: json['clientCode']?.toString(),
      clientName: json['clientName']?.toString(),
      clientStatus: json['clientStatus']?.toString(),
    );
  }
}

class SyncEventResult {
  const SyncEventResult({
    required this.eventId,
    required this.result,
    this.message,
  });

  final String eventId;
  final String result;
  final String? message;
}

class SyncPushResponse {
  const SyncPushResponse({required this.results, this.serverTime});

  final List<SyncEventResult> results;
  final String? serverTime;
}

class SyncPullResponse {
  const SyncPullResponse({
    required this.changes,
    this.cursor,
    this.hasMore = false,
  });

  final List<Map<String, dynamic>> changes;
  final String? cursor;

  /// O servidor tem mais alterações depois deste cursor.
  final bool hasMore;
}

/// Cliente HTTP da API Spring (`/api/v1`).
///
/// - injeta o access token e o `X-Device-Id`;
/// - em 401, tenta renovar a sessão uma única vez e repete o pedido;
/// - traduz erros da API (`ApiError`) para [ApiException] em português.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required String deviceId,
    this.onSessionRefreshed,
  }) : _baseUrl = _normalizeBaseUrl(baseUrl),
       deviceId = deviceId {
    _configureDio();
  }

  String _baseUrl;
  String deviceId;
  String accessToken = '';
  String refreshToken = '';
  SessionRefreshed? onSessionRefreshed;

  late final Dio _dio;
  late final Dio _refreshDio;
  Future<bool>? _refreshInFlight;

  String get baseUrl => _baseUrl;

  void _configureDio() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: AppConfig.apiTimeout,
        receiveTimeout: AppConfig.apiTimeout,
        sendTimeout: AppConfig.apiTimeout,
        headers: {'Accept': 'application/json'},
      ),
    );
    _refreshDio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: AppConfig.apiTimeout,
        receiveTimeout: AppConfig.apiTimeout,
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }
          options.headers['X-Device-Id'] = deviceId;
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final alreadyRetried = error.requestOptions.extra['retried'] == true;
          final isAuthCall = path.contains('/auth/');
          if (status == 401 && !alreadyRetried && !isAuthCall) {
            final refreshed = await _refreshSession();
            if (refreshed) {
              error.requestOptions.extra['retried'] = true;
              try {
                final response = await _dio.fetch(error.requestOptions);
                return handler.resolve(response);
              } on DioException catch (retryError) {
                return handler.next(retryError);
              }
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  void updateBaseUrl(String baseUrl) {
    _baseUrl = _normalizeBaseUrl(baseUrl);
    _dio.options.baseUrl = _baseUrl;
    _refreshDio.options.baseUrl = _baseUrl;
  }

  void setSession(AuthSession? session) {
    accessToken = session?.accessToken ?? '';
    refreshToken = session?.refreshToken ?? '';
  }

  void clearSession() {
    accessToken = '';
    refreshToken = '';
  }

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final response = await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/auth/login',
        data: {
          'username': username,
          'password': password,
          'deviceId': deviceId,
        },
      ),
    );
    final session = AuthSession.fromTokenJson(_asMap(response.data));
    setSession(session);
    return session;
  }

  /// Se o servidor já tem o gestor configurado (onboarding feito).
  Future<bool> setupConfigured() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/setup'),
    );
    return _asMap(response.data)['configured'] != false;
  }

  /// Configuração inicial: utilizador e senha do gestor.
  Future<void> setup({
    required String fullName,
    required String username,
    required String password,
  }) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/setup',
        data: {
          'fullName': fullName,
          'username': username,
          'password': password,
        },
      ),
    );
  }

  Future<void> logout() async {
    final token = refreshToken;
    if (token.isEmpty) return;
    try {
      await _request(
        () => _dio.post(
          '${AppConfig.apiPrefix}/auth/logout',
          data: {'refreshToken': token},
        ),
      );
    } on ApiException {
      // A revogação no servidor é best-effort; a sessão local é sempre limpa.
    } finally {
      clearSession();
    }
  }

  Future<AuthSession> me() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/me'),
    );
    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      user: UserSummary.fromJson(_asMap(response.data)),
      obtainedAt: DateTime.now().toUtc(),
    );
  }

  Future<PageResult<Client>> listClients({
    String? query,
    ClientStatus? status,
    int page = 0,
    int size = 50,
  }) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/clients',
        queryParameters: {
          if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
          if (status != null) 'status': status.code,
          'page': page,
          'size': size,
          'sort': 'createdAt,desc',
        },
      ),
    );
    final data = _asMap(response.data);
    final content = (data['content'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Client.fromApiJson(Map<String, dynamic>.from(item)))
        .toList();
    return PageResult(
      content: content,
      page: (data['page'] as num?)?.toInt() ?? page,
      size: (data['size'] as num?)?.toInt() ?? size,
      totalElements: (data['totalElements'] as num?)?.toInt() ?? content.length,
      totalPages: (data['totalPages'] as num?)?.toInt() ?? 1,
    );
  }

  Future<Client> getClient(String id) async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/clients/$id'),
    );
    return Client.fromApiJson(_asMap(response.data));
  }

  Future<Client> createClient(Map<String, dynamic> body) async {
    final response = await _request(
      () => _dio.post('${AppConfig.apiPrefix}/clients', data: body),
    );
    return Client.fromApiJson(_asMap(response.data));
  }

  Future<ApiPhoneCheck> checkPhone(String phone) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/clients/check-phone',
        queryParameters: {'phone': phone},
      ),
    );
    return ApiPhoneCheck.fromJson(_asMap(response.data));
  }

  Future<Client> changeClientStatus(
    String id,
    ClientStatus status, {
    String? reason,
  }) async {
    final response = await _request(
      () => _dio.patch(
        '${AppConfig.apiPrefix}/clients/$id/status',
        data: {
          'status': status.code,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        },
      ),
    );
    return Client.fromApiJson(_asMap(response.data));
  }

  // ------------------------------------------------------------ Utilizadores

  /// Palavra-passe de uma conta de entregador ou operador (só o gestor).
  Future<String> revealUserPassword(String id) async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/users/$id/password'),
    );
    final data = response.data;
    final password = data is Map ? data['password'] as String? : null;
    if (password == null || password.isEmpty) {
      throw const ApiException(message: 'Palavra-passe indisponível.');
    }
    return password;
  }

  Future<List<ManagedUser>> listUsers({String? role}) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/users',
        queryParameters: {if (role != null) 'role': role},
      ),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map)
            ManagedUser.fromApiJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<ManagedUser> createUser({
    required String username,
    required String fullName,
    required String password,
    required Set<String> roles,
    String? email,
  }) async {
    final response = await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/users',
        data: {
          'username': username,
          'fullName': fullName,
          'password': password,
          'roles': roles.toList(),
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        },
      ),
    );
    return ManagedUser.fromApiJson(_asMap(response.data));
  }

  Future<ManagedUser> updateUser(
    String id, {
    String? fullName,
    Set<String>? roles,
    bool? active,
  }) async {
    final response = await _request(
      () => _dio.patch(
        '${AppConfig.apiPrefix}/users/$id',
        data: {
          if (fullName != null) 'fullName': fullName,
          if (roles != null) 'roles': roles.toList(),
          if (active != null) 'status': active ? 'ACTIVE' : 'DISABLED',
        },
      ),
    );
    return ManagedUser.fromApiJson(_asMap(response.data));
  }

  Future<void> resetUserPassword(String id, String password) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/users/$id/password',
        data: {'password': password},
      ),
    );
  }

  // ------------------------------------------------ Garrafões dos clientes

  Future<List<Map<String, dynamic>>> bottlesOf({
    required String holderType,
    String? holderId,
    int size = 50,
  }) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/bottles',
        queryParameters: {
          'holderType': holderType,
          'holderId': ?holderId,
          'size': size,
          'sort': 'code,asc',
        },
      ),
    );
    final data = _asMap(response.data);
    return [
      for (final item in (data['content'] as List? ?? const []))
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Se o cliente já existe no servidor (foi sincronizado).
  Future<bool> clientExists(String clientId) async {
    try {
      await _request(
        () => _dio.get('${AppConfig.apiPrefix}/clients/$clientId'),
      );
      return true;
    } on ApiException catch (e) {
      if (e.status == 404) return false;
      rethrow;
    }
  }

  /// Ajuste de garrafões aprovado pela gestão (atribuir ou retirar).
  Future<void> adjustBottles({
    required List<String> bottleIds,
    required String toState,
    required String toHolderType,
    String? toHolderId,
    required String reason,
  }) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/bottles/move',
        data: {
          'bottleIds': bottleIds,
          'movementType': 'ADJUSTMENT',
          'toState': toState,
          'toHolderType': toHolderType,
          'toHolderId': ?toHolderId,
          'reason': reason,
        },
      ),
    );
  }

  // --------------------------------------------------------- Conta do gestor

  Future<void> updateMe({required String fullName}) async {
    await _request(
      () =>
          _dio.patch('${AppConfig.apiPrefix}/me', data: {'fullName': fullName}),
    );
  }

  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/me/password',
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      ),
    );
  }

  // ---------------------------------------------------------------- Produtos

  Future<List<Map<String, dynamic>>> listProducts() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/products'),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  Future<Map<String, dynamic>> saveProduct({
    String? id,
    required String name,
    String? sizeLabel,
    required double unitPrice,
    required bool active,
  }) async {
    final body = {
      'name': name,
      'sizeLabel': sizeLabel,
      'unitPrice': unitPrice,
      'active': active,
    };
    final response = await _request(
      () => id == null
          ? _dio.post('${AppConfig.apiPrefix}/products', data: body)
          : _dio.put('${AppConfig.apiPrefix}/products/$id', data: body),
    );
    return _asMap(response.data);
  }

  // ------------------------------------------- Planos, promoções, subscrições

  List<Map<String, dynamic>> _asList(dynamic data) => [
    if (data is List)
      for (final item in data)
        if (item is Map) Map<String, dynamic>.from(item),
  ];

  Future<List<Map<String, dynamic>>> listPlans() async {
    final r = await _request(() => _dio.get('${AppConfig.apiPrefix}/plans'));
    return _asList(r.data);
  }

  Future<void> savePlan({
    String? id,
    required Map<String, dynamic> body,
  }) async {
    await _request(
      () => id == null
          ? _dio.post('${AppConfig.apiPrefix}/plans', data: body)
          : _dio.put('${AppConfig.apiPrefix}/plans/$id', data: body),
    );
  }

  Future<List<Map<String, dynamic>>> listPromotions() async {
    final r = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/promotions'),
    );
    return _asList(r.data);
  }

  Future<void> savePromotion({
    String? id,
    required Map<String, dynamic> body,
  }) async {
    await _request(
      () => id == null
          ? _dio.post('${AppConfig.apiPrefix}/promotions', data: body)
          : _dio.put('${AppConfig.apiPrefix}/promotions/$id', data: body),
    );
  }

  Future<List<Map<String, dynamic>>> subscriptionsOf(String clientId) async {
    final r = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/subscriptions',
        queryParameters: {'clientId': clientId},
      ),
    );
    return _asList(r.data);
  }

  /// Subscrições de todos os clientes (cópia local da gestão).
  Future<List<Map<String, dynamic>>> allSubscriptions() async {
    final r = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/subscriptions'),
    );
    return _asList(r.data);
  }

  /// Todos os garrafões (cópia local da gestão), página a página.
  Future<List<Map<String, dynamic>>> allBottles() async {
    final all = <Map<String, dynamic>>[];
    for (var page = 0; page < 50; page++) {
      final response = await _request(
        () => _dio.get(
          '${AppConfig.apiPrefix}/bottles',
          queryParameters: {'page': page, 'size': 500, 'sort': 'code,asc'},
        ),
      );
      final data = _asMap(response.data);
      final content = data['content'] as List? ?? const [];
      for (final item in content) {
        if (item is Map) all.add(Map<String, dynamic>.from(item));
      }
      if (data['last'] == true || content.isEmpty) break;
    }
    return all;
  }

  Future<void> subscribe({
    required String clientId,
    required String planId,
    String? promotionId,
    required DateTime startsOn,
  }) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/subscriptions',
        data: {
          'clientId': clientId,
          'planId': planId,
          'promotionId': ?promotionId,
          'startsOn': _day(startsOn),
        },
      ),
    );
  }

  Future<void> endSubscription(String id, String reason) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/subscriptions/$id/end',
        data: {'reason': reason},
      ),
    );
  }

  Future<void> extraDelivery(String id, DateTime date, int bottles) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/subscriptions/$id/extra',
        data: {'date': _day(date), 'bottles': bottles},
      ),
    );
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---------------------------------------------------- Categorias financeiras

  Future<List<Map<String, dynamic>>> listFinanceCategories() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/finance/categories'),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  Future<Map<String, dynamic>> saveFinanceCategory({
    String? id,
    required String name,
    required String type,
    bool active = true,
  }) async {
    final body = {'name': name, 'type': type, 'active': active};
    final response = await _request(
      () => id == null
          ? _dio.post('${AppConfig.apiPrefix}/finance/categories', data: body)
          : _dio.patch(
              '${AppConfig.apiPrefix}/finance/categories/$id',
              data: body,
            ),
    );
    return _asMap(response.data);
  }

  // --------------------------------------------------------------- Garrafões

  /// Saldos agregados por estado e detentor (`GET /bottles/balances`).
  Future<List<Map<String, dynamic>>> bottleBalances() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/bottles/balances'),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Entrada de garrafões novos no armazém, sempre cheios. O servidor gera
  /// os códigos GAR-. Devolve os códigos criados.
  Future<List<String>> bottleStockEntry(int quantity) async {
    final typeId = await _bottleTypeId();
    final response = await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/bottles/stock-entry',
        data: {
          'bottleTypeId': typeId,
          'quantity': quantity,
          'physicalState': 'CHEIO',
          'reason': 'Entrada de garrafões novos',
        },
      ),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map && item['code'] != null) item['code'].toString(),
    ];
  }

  /// Tipo de garrafão ativo; sem nenhum, cria o "Garrafão 20 L".
  Future<String> _bottleTypeId() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/bottles/types'),
    );
    final data = response.data;
    if (data is List) {
      for (final t in data) {
        if (t is Map && t['active'] != false) return t['id'].toString();
      }
    }
    final created = await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/bottles/types',
        data: {'name': 'Garrafão 20 L', 'capacityLiters': 20},
      ),
    );
    return _asMap(created.data)['id'].toString();
  }

  // -------------------------------------------------------------- Relatórios

  /// Relatório tabular (`GET /reports/{kind}`): title, subtitle, columns, rows, totals.
  Future<Map<String, dynamic>> report(
    String kind, {
    required DateTime from,
    required DateTime to,
    String? status,
  }) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/reports/$kind',
        queryParameters: _reportQuery(from, to, status),
      ),
    );
    return _asMap(response.data);
  }

  /// Ficheiro exportado (`GET /exports/{kind}.{csv|pdf}`), em bytes.
  Future<List<int>> exportReport(
    String kind,
    String format, {
    required DateTime from,
    required DateTime to,
    String? status,
  }) async {
    final response = await _request(
      () => _dio.get<List<int>>(
        '${AppConfig.apiPrefix}/exports/$kind.$format',
        queryParameters: _reportQuery(from, to, status),
        options: Options(responseType: ResponseType.bytes),
      ),
    );
    return response.data as List<int>;
  }

  static Map<String, dynamic> _reportQuery(
    DateTime from,
    DateTime to,
    String? status,
  ) {
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return {
      'from': day(from),
      'to': day(to),
      if (status != null && status.isNotEmpty) 'status': status,
    };
  }

  // ----------------------------------------------------------------- Alertas

  Future<List<Map<String, dynamic>>> alerts() async {
    final response = await _request(
      () => _dio.get('${AppConfig.apiPrefix}/alerts'),
    );
    final data = response.data;
    return [
      if (data is List)
        for (final item in data)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// Reavalia estados e alertas no servidor (sem esperar pelo agendador).
  Future<void> evaluateAlerts() async {
    await _request(() => _dio.post('${AppConfig.apiPrefix}/alerts/evaluate'));
  }

  Future<void> readAlert(String id) async {
    await _request(() => _dio.post('${AppConfig.apiPrefix}/alerts/$id/read'));
  }

  Future<void> silenceAlert(String id, String reason) async {
    await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/alerts/$id/silence',
        data: {'reason': reason},
      ),
    );
  }

  bool get hasSession => accessToken.isNotEmpty;

  Future<bool> health() async {
    try {
      final response = await _dio.get(
        '/actuator/health',
        options: Options(
          receiveTimeout: const Duration(seconds: 5),
          sendTimeout: const Duration(seconds: 5),
        ),
      );
      final data = _asMap(response.data);
      return data['status'] == 'UP';
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) {
        // Ambiente sem actuator: a API está a responder.
        return true;
      }
      throw _translate(error);
    }
  }

  Future<SyncPushResponse> syncPush(List<Map<String, dynamic>> events) async {
    final response = await _request(
      () => _dio.post(
        '${AppConfig.apiPrefix}/sync/push',
        data: {'device_id': deviceId, 'events': events},
      ),
    );
    final data = _asMap(response.data);
    final rawResults = data['results'];
    final results = <SyncEventResult>[];
    if (rawResults is List) {
      for (final item in rawResults) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final result =
              map['result']?.toString() ??
              map['status']?.toString() ??
              'UNKNOWN';
          results.add(
            SyncEventResult(
              eventId:
                  map['event_id']?.toString() ??
                  map['eventId']?.toString() ??
                  '',
              result: result,
              message: map['message']?.toString() ?? map['reason']?.toString(),
            ),
          );
        }
      }
    } else if (rawResults is Map) {
      rawResults.forEach((key, value) {
        final message = value is Map ? value['message']?.toString() : null;
        final result = value is Map
            ? (value['result']?.toString() ?? 'UNKNOWN')
            : value.toString();
        results.add(
          SyncEventResult(
            eventId: key.toString(),
            result: result,
            message: message,
          ),
        );
      });
    }
    if (results.isEmpty && events.isNotEmpty) {
      throw const ApiException(
        message: 'Resposta de sincronização inválida: faltam resultados.',
        code: 'INVALID_SYNC_RESPONSE',
      );
    }
    return SyncPushResponse(
      results: results,
      serverTime: data['server_time']?.toString(),
    );
  }

  Future<SyncPullResponse> syncPull({String? cursor}) async {
    final response = await _request(
      () => _dio.get(
        '${AppConfig.apiPrefix}/sync/pull',
        queryParameters: {
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        },
      ),
    );
    final data = _asMap(response.data);
    final rawChanges = data['changes'] ?? data['events'] ?? const [];
    final changes = <Map<String, dynamic>>[];
    if (rawChanges is List) {
      for (final item in rawChanges) {
        if (item is Map) changes.add(Map<String, dynamic>.from(item));
      }
    }
    return SyncPullResponse(
      changes: changes,
      cursor: data['cursor']?.toString() ?? data['next_cursor']?.toString(),
      hasMore: data['has_more'] == true || data['hasMore'] == true,
    );
  }

  Future<Response<dynamic>> _request(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      return await call();
    } on DioException catch (error) {
      throw _translate(error);
    }
  }

  ApiException _translate(DioException error) {
    final response = error.response;
    if (response != null) {
      final apiError = ApiError.fromResponseData(
        response.data,
        response.statusCode ?? 0,
      );
      return ApiException.fromApiError(apiError);
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => ApiException.network(
        'A API Jolaju demorou demasiado a responder. '
        'Verifique a ligação e tente novamente.',
      ),
      DioExceptionType.connectionError ||
      DioExceptionType.unknown => ApiException.network(),
      DioExceptionType.cancel => const ApiException(
        message: 'Pedido cancelado.',
        code: 'CANCELLED',
      ),
      DioExceptionType.badCertificate => const ApiException(
        message: 'O certificado HTTPS do servidor não é válido.',
        code: 'BAD_CERTIFICATE',
      ),
      DioExceptionType.badResponse => ApiException(
        message: ApiError.defaultMessageForStatus(
          error.response?.statusCode ?? 0,
        ),
        status: error.response?.statusCode ?? 0,
      ),
      DioExceptionType.transformTimeout => ApiException.network(
        'A API Jolaju demorou demasiado a processar a resposta. '
        'Verifique a ligação e tente novamente.',
      ),
    };
  }

  Future<bool> _refreshSession() {
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;
    final future = _doRefresh();
    _refreshInFlight = future;
    return future.whenComplete(() => _refreshInFlight = null);
  }

  Future<bool> _doRefresh() async {
    if (refreshToken.isEmpty) return false;
    try {
      final response = await _refreshDio.post(
        '${AppConfig.apiPrefix}/auth/refresh',
        data: {'refreshToken': refreshToken, 'deviceId': deviceId},
        options: Options(headers: {'X-Device-Id': deviceId}),
      );
      final session = AuthSession.fromTokenJson(_asMap(response.data));
      if (session.accessToken.isEmpty) return false;
      setSession(session);
      final callback = onSessionRefreshed;
      if (callback != null) {
        await callback(session);
      }
      return true;
    } on DioException {
      clearSession();
      return false;
    }
  }

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return const {};
  }

  static String _normalizeBaseUrl(String value) {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    return url;
  }
}
