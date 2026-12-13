/// Configuração central da aplicação.
///
/// O URL da API pode ser alterado no arranque sem mexer no código:
/// `flutter run --dart-define=JOLAJU_API_URL=https://api.exemplo.ao/api/v1`
class AppConfig {
  AppConfig._();

  static const String appName = 'Jolaju App';
  static const String appVersion = '1.0.0';

  /// Emulador Android: 10.0.2.2 aponta para o localhost da máquina.
  /// Dispositivo físico: substituir pelo IP/host da API.
  static const String apiBaseUrl = String.fromEnvironment(
    'JOLAJU_API_URL',
    // Desenvolvimento no Render. Outro servidor: --dart-define=JOLAJU_API_URL=…
    defaultValue: 'https://api-dev.jolaju.shop/api/v1',
  );

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration refreshTimeout = Duration(seconds: 12);

  /// Dados de demonstração apenas quando a base local está vazia.
  /// Desativar em produção através do construtor da app.
  static const bool enableDemoSeed = bool.fromEnvironment(
    'JOLAJU_DEMO_DATA',
    defaultValue: false,
  );

  /// Gestor inicial, igual ao `bootstrap-admin` da API: existe também neste
  /// telefone, para entrar com ou sem ligação ao servidor.
  static const String bootstrapUsername = String.fromEnvironment(
    'JOLAJU_ADMIN_USERNAME',
    defaultValue: 'admin',
  );
  static const String bootstrapPassword = String.fromEnvironment(
    'JOLAJU_ADMIN_PASSWORD',
    defaultValue: 'admin123',
  );

  static const int syncBatchSize = 50;
}
