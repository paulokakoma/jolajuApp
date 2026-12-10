/// Configuração global da aplicação.
///
/// O URL da API pode ser definido em tempo de compilação:
/// `flutter run -d windows --dart-define=JOLAJU_API_URL=https://api.jolaju.ao`
/// e alterado em tempo de execução no ecrã de Configurações (guardado no SQLite).
class AppConfig {
  AppConfig._();

  static const String appName = 'Jolaju App';
  static const String appVersion = '1.0.0';
  static const String companyName = 'Jolaju';

  static const String defaultApiBaseUrl = String.fromEnvironment(
    'JOLAJU_API_URL',
    defaultValue: 'http://localhost:8080',
  );

  static const bool requireLogin = bool.fromEnvironment(
    'JOLAJU_REQUIRE_LOGIN',
    // Desligado durante o desenvolvimento da home page.
    // Para voltar a exigir login: --dart-define=JOLAJU_REQUIRE_LOGIN=true
    defaultValue: false,
  );

  static const String apiPrefix = '/api/v1';

  /// Fuso oficial de apresentação. As datas são guardadas em UTC.
  static const String timezone = 'Africa/Luanda';
  static const String currencyCode = 'AOA';
  static const String locale = 'pt_AO';

  static const int outboxBatchSize = 50;
  static const Duration apiTimeout = Duration(seconds: 20);
}
