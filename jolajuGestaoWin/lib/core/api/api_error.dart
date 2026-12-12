import 'package:flutter/foundation.dart';

/// Erro devolvido pela API, no formato de `com.jolaju.backend.common.api.ApiError`.
@immutable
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
    final rawTimestamp = json['timestamp'] as String?;
    return ApiError(
      timestamp: rawTimestamp == null ? null : DateTime.tryParse(rawTimestamp),
      status: (json['status'] as num?)?.toInt() ?? 0,
      code: json['code'] as String? ?? 'UNKNOWN',
      message: json['message'] as String? ?? 'Ocorreu um erro inesperado.',
      path: json['path'] as String?,
    );
  }

  factory ApiError.fromResponseData(dynamic data, int statusCode) {
    if (data is Map<String, dynamic>) {
      final error = ApiError.fromJson(data);
      if (error.status != 0) return error;
      return ApiError(
        status: statusCode,
        code: error.code,
        message: error.message,
      );
    }
    if (data is Map) {
      return ApiError.fromJson(Map<String, dynamic>.from(data));
    }
    return ApiError(
      status: statusCode,
      code: 'HTTP_$statusCode',
      message: defaultMessageForStatus(statusCode),
    );
  }

  static String defaultMessageForStatus(int status) {
    return switch (status) {
      400 => 'Os dados enviados são inválidos.',
      401 => 'A sessão expirou. Inicie sessão novamente.',
      403 => 'Não tem permissão para esta operação.',
      404 => 'O recurso pedido não foi encontrado.',
      409 => 'Já existe um registo com estes dados.',
      422 => 'Os dados não puderam ser processados.',
      >= 500 => 'O servidor não está disponível. Tente novamente.',
      _ => 'Ocorreu um erro de comunicação.',
    };
  }

  @override
  String toString() => 'ApiError($status, $code): $message';
}

/// Exceção amigável usada pela UI. Preserva o código e o estado HTTP da API.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.code = 'API_ERROR',
    this.status = 0,
    this.isNetworkError = false,
    this.isUnauthorized = false,
  });

  final String message;
  final String code;
  final int status;
  final bool isNetworkError;
  final bool isUnauthorized;

  factory ApiException.fromApiError(ApiError error) {
    return ApiException(
      message: error.message,
      code: error.code,
      status: error.status,
      isUnauthorized: error.status == 401,
    );
  }

  factory ApiException.network([String? message]) {
    return ApiException(
      message:
          message ??
          'Sem ligação à API Jolaju. Pode continuar a trabalhar offline.',
      code: 'NETWORK_ERROR',
      isNetworkError: true,
    );
  }

  factory ApiException.unavailable(String message) {
    return ApiException(message: message, code: 'NOT_AVAILABLE', status: 404);
  }

  @override
  String toString() => message;
}
