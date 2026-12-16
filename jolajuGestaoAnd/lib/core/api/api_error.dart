import 'dart:convert';

/// Corpo de erro devolvido pela API (`ApiError`).
class ApiError {
  const ApiError({
    required this.status,
    required this.code,
    required this.message,
    this.timestamp,
    this.path,
  });

  final DateTime? timestamp;
  final int status;
  final String code;
  final String message;
  final String? path;

  factory ApiError.fromJson(Map<String, dynamic> json) {
    return ApiError(
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? ''),
      status: _asInt(json['status']) ?? 0,
      code: (json['code'] ?? 'UNKNOWN').toString(),
      message: (json['message'] ?? 'Ocorreu um erro.').toString(),
      path: json['path']?.toString(),
    );
  }

  /// Lê o corpo JSON devolvido pela API. Nunca lança: devolve `null` se o
  /// corpo não tiver o formato esperado.
  static ApiError? tryParse(String? body) {
    if (body == null || body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return ApiError.fromJson(decoded);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static ApiError fallback(int status, {String? message}) {
    return ApiError(
      status: status,
      code: _fallbackCode(status),
      message: message ?? _fallbackMessage(status),
    );
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static String _fallbackCode(int status) {
    return switch (status) {
      400 => 'BAD_REQUEST',
      401 => 'UNAUTHORIZED',
      403 => 'FORBIDDEN',
      404 => 'NOT_FOUND',
      409 => 'CONFLICT',
      422 => 'UNPROCESSABLE_ENTITY',
      429 => 'TOO_MANY_REQUESTS',
      >= 500 => 'SERVER_ERROR',
      _ => 'HTTP_$status',
    };
  }

  static String _fallbackMessage(int status) {
    return switch (status) {
      400 => 'Os dados enviados são inválidos.',
      401 => 'A sessão expirou. Inicie sessão novamente.',
      403 => 'Não tem permissão para esta operação.',
      404 => 'O recurso pedido não foi encontrado.',
      409 => 'Já existe um registo com estes dados.',
      422 => 'Os dados não puderam ser processados.',
      429 => 'Demasiados pedidos. Tente novamente em instantes.',
      >= 500 => 'O servidor não conseguiu concluir o pedido.',
      _ => 'Não foi possível concluir o pedido.',
    };
  }
}

/// Exceção única usada pelo cliente HTTP. Preserva o código e a mensagem
/// devolvidos pela API para que a UI possa explicar o problema ao utilizador.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.code = 'UNKNOWN',
    this.path,
    this.isNetworkError = false,
  });

  factory ApiException.fromApiError(ApiError error, {int? statusCode}) {
    return ApiException(
      message: error.message,
      statusCode: statusCode ?? (error.status == 0 ? null : error.status),
      code: error.code,
      path: error.path,
    );
  }

  factory ApiException.fromResponse({
    required int statusCode,
    String? body,
    String? path,
  }) {
    final parsed = ApiError.tryParse(body);
    final error = parsed ?? ApiError.fallback(statusCode);
    return ApiException(
      message: error.message,
      statusCode: statusCode,
      code: error.code,
      path: path ?? error.path,
    );
  }

  factory ApiException.network([String? detail]) {
    return ApiException(
      message:
          detail ??
          'Sem ligação ao servidor. Os dados locais continuam disponíveis.',
      code: 'NETWORK_ERROR',
      isNetworkError: true,
    );
  }

  final String message;
  final int? statusCode;
  final String code;
  final String? path;
  final bool isNetworkError;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isEndpointMissing => statusCode == 404 || statusCode == 405;

  @override
  String toString() => message;
}
