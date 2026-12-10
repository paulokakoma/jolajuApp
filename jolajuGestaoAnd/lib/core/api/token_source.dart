/// Contrato mínimo que o cliente HTTP usa para obter e renovar a sessão.
abstract interface class TokenSource {
  String? get accessToken;

  /// Tenta renovar o token de acesso. Devolve `true` em caso de sucesso.
  Future<bool> refresh();

  /// Limpa a sessão local quando a renovação falha de forma definitiva.
  Future<void> forceLogout();
}
