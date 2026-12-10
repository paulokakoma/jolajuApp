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
    defaultValue: 'http://10.0.2.2:8080/api/v1',
  );

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration refreshTimeout = Duration(seconds: 12);

  /// Dados de demonstração apenas quando a base local está vazia.
  /// Desativar em produção através do construtor da app.
  static const bool enableDemoSeed = bool.fromEnvironment(
    'JOLAJU_DEMO_DATA',
    defaultValue: true,
  );

  static const int syncBatchSize = 50;
}
