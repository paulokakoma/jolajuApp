import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_error.dart';
import 'token_source.dart';

/// Cliente HTTP fino sobre `package:http`.
///
/// Responsabilidades:
/// - compor o URL `/api/v1` e cabeçalhos comuns (`Authorization`, `X-Device-Id`);
/// - renovar o token e repetir o pedido uma vez em caso de `401`;
/// - converter `ApiError` e falhas de rede em [ApiException].
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.tokenSource,
    required this.deviceId,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final TokenSource tokenSource;
  final String deviceId;
  final http.Client _http;

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$normalizedBase$normalizedPath').replace(
      queryParameters: query == null || query.isEmpty ? null : query,
    );
  }

  Map<String, String> _headers({bool json = true}) {
    final token = tokenSource.accessToken;
    return {
      if (json) 'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'X-Device-Id': deviceId,
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<Object?> get(
    String path, {
    Map<String, String>? query,
  }) {
    return _send(() => _http.get(_uri(path, query), headers: _headers()));
  }

  Future<Object?> post(String path, {Object? body}) {
    return _send(
      () => _http.post(
        _uri(path),
        headers: _headers(),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Object?> patch(String path, {Object? body}) {
    return _send(
      () => _http.patch(
        _uri(path),
        headers: _headers(),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Object?> put(String path, {Object? body}) {
    return _send(
      () => _http.put(
        _uri(path),
        headers: _headers(),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Object?> delete(String path) {
    return _send(() => _http.delete(_uri(path), headers: _headers()));
  }

  Future<Object?> _send(
    Future<http.Response> Function() request, {
    bool retryAfterRefresh = true,
  }) async {
    http.Response response;
    try {
      response = await request().timeout(AppConfig.requestTimeout);
    } on TimeoutException {
      throw ApiException.network('O servidor demorou demasiado a responder.');
    } on SocketException {
      throw ApiException.network();
    } on http.ClientException {
      throw ApiException.network();
    }

    if (response.statusCode == 401 && retryAfterRefresh) {
      final refreshed = await tokenSource.refresh();
      if (refreshed) {
        return _send(request, retryAfterRefresh: false);
      }
      await tokenSource.forceLogout();
      throw ApiException.fromResponse(
        statusCode: 401,
        body: _decodeBody(response),
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException.fromResponse(
        statusCode: response.statusCode,
        body: _decodeBody(response),
      );
    }

    if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
      return null;
    }

    final body = _decodeBody(response);
    if (body == null || body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      throw ApiException(
        message: 'A resposta do servidor não tem um formato válido.',
        statusCode: response.statusCode,
        code: 'INVALID_RESPONSE',
      );
    }
  }

  String? _decodeBody(http.Response response) {
    try {
      return utf8.decode(response.bodyBytes);
    } on FormatException {
      return response.body;
    }
  }

  void close() => _http.close();
}
