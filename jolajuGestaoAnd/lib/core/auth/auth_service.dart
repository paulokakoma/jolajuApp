import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../api/api_error.dart';
import '../config/app_config.dart';
import 'user_profile.dart';

/// Abstração sobre o armazenamento seguro para permitir testes e troca de
/// implementação sem tocar no resto da app.
abstract interface class SessionStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<List<String>> keys();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String sessionKey = 'jolaju_session_v1';
  static const String deviceIdKey = 'jolaju_device_id_v1';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<List<String>> keys() async => (await _storage.readAll()).keys.toList();
}

/// Comunicação direta com `/auth/*`. Não usa [ApiClient] para evitar
/// dependência circular com a própria sessão.
class AuthService {
  AuthService({required this.baseUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  Uri _uri(String path) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path');
  }

  Future<AuthSessionData> login({
    required String username,
    required String password,
    required String deviceId,
  }) async {
    return _postAuth('/auth/login', {
      'username': username.trim(),
      'password': password,
      'deviceId': deviceId,
    }, deviceId: deviceId);
  }

  Future<AuthSessionData> refresh({
    required String refreshToken,
    required String deviceId,
  }) async {
    return _postAuth('/auth/refresh', {
      'refreshToken': refreshToken,
      'deviceId': deviceId,
    }, deviceId: deviceId);
  }

  Future<void> logout({required String refreshToken}) async {
    try {
      final response = await _http
          .post(
            _uri('/auth/logout'),
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(AppConfig.refreshTimeout);
      if (response.statusCode >= 400 && response.statusCode != 401) {
        // A revogação é best-effort: o token local é sempre apagado.
        return;
      }
    } on Exception {
      // Sem rede: a sessão local é limpa de qualquer forma.
    }
  }

  /// Se o servidor já tem o gestor configurado (onboarding feito).
  Future<bool> setupConfigured() async {
    final response = await _request(
      () => _http.get(_uri('/setup'), headers: {'Accept': 'application/json'}),
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    return !(decoded is Map && decoded['configured'] == false);
  }

  /// Configuração inicial: utilizador e senha do gestor.
  Future<void> setup({
    required String fullName,
    required String username,
    required String password,
  }) async {
    await _request(
      () => _http.post(
        _uri('/setup'),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'fullName': fullName,
          'username': username,
          'password': password,
        }),
      ),
    );
  }

  Future<UserProfile> me({required String accessToken}) async {
    final response = await _request(
      () => _http.get(
        _uri('/me'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
      ),
    );
    final decoded = jsonDecode(
      response.bodyBytes.isEmpty ? '{}' : utf8.decode(response.bodyBytes),
    );
    if (decoded is! Map) {
      throw const ApiException(
        message: 'A resposta do servidor não tem um formato válido.',
        code: 'INVALID_RESPONSE',
      );
    }
    return UserProfile.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<AuthSessionData> _postAuth(
    String path,
    Map<String, Object?> body, {
    required String deviceId,
  }) async {
    final response = await _request(
      () => _http.post(
        _uri(path),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
          'X-Device-Id': deviceId,
        },
        body: jsonEncode(body),
      ),
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw const ApiException(
        message: 'A resposta do servidor não tem um formato válido.',
        code: 'INVALID_RESPONSE',
      );
    }
    try {
      return AuthSessionData.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      throw const ApiException(
        message: 'A resposta de autenticação é inválida.',
        code: 'INVALID_AUTH_RESPONSE',
      );
    }
  }

  Future<http.Response> _request(
    Future<http.Response> Function() request,
  ) async {
    http.Response response;
    try {
      response = await request().timeout(AppConfig.requestTimeout);
    } on TimeoutException {
      throw ApiException.network('O servidor demorou demasiado a responder.');
    } on Exception {
      throw ApiException.network();
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException.fromResponse(
        statusCode: response.statusCode,
        body: utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    }
    return response;
  }
}
