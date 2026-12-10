/// Erro de negócio local ou de validação, com mensagem pronta para a UI.
class AppException implements Exception {
  const AppException(this.message, {this.code = 'APP_ERROR'});

  final String message;
  final String code;

  @override
  String toString() => message;
}
