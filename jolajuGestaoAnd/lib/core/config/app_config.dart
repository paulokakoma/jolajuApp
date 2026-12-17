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
    // Servidor na Fly.io (api-dev.jolaju.shop). Outro: --dart-define=JOLAJU_API_URL=…
    defaultValue: 'https://api-dev.jolaju.shop/api/v1',
  );

  // Generoso: um servidor a acordar (plano gratuito) pode levar ~1 minuto.
  // Tudo grava primeiro no telemóvel, por isso ninguém fica à espera disto.
  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration refreshTimeout = Duration(seconds: 90);

  static const int syncBatchSize = 50;

  /// Conta de operador pronta no telemóvel para o cadastro porta-a-porta.
  /// Os valores padrão são os mesmos do bootstrap do servidor; podem ser
  /// alterados com --dart-define sem tocar no código.
  static const String operatorUsername = String.fromEnvironment(
    'JOLAJU_OPERATOR_USERNAME',
    defaultValue: 'lando',
  );
  static const String operatorPassword = String.fromEnvironment(
    'JOLAJU_OPERATOR_PASSWORD',
    defaultValue: 'lando123',
  );
  static const String operatorFullName = String.fromEnvironment(
    'JOLAJU_OPERATOR_NAME',
    defaultValue: 'Lando Pedro',
  );
}
