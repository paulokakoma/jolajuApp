import 'dart:io';

import 'package:flutter/foundation.dart';

/// Configuração global da aplicação.
///
/// O URL da API pode ser definido em tempo de compilação:
/// `flutter run -d windows --dart-define=JOLAJU_API_URL=https://api.jolaju.ao`
/// e alterado em tempo de execução no ecrã de Configurações (guardado no SQLite).
class AppConfig {
  AppConfig._();

  static const String appName = 'Jolaju App';
  /// Versão instalada: o instalador é compilado com
  /// `--dart-define=JOLAJU_APP_VERSION=X.Y.Z` (ver o workflow do instalador).
  static const String appVersion = String.fromEnvironment(
    'JOLAJU_APP_VERSION',
    defaultValue: '1.0.0',
  );
  static const String companyName = 'Jolaju';

  /// Se o URL da API foi indicado no arranque (--dart-define=JOLAJU_API_URL).
  static const bool apiUrlDefined = bool.hasEnvironment('JOLAJU_API_URL');

  static const String defaultApiBaseUrl = String.fromEnvironment(
    'JOLAJU_API_URL',
    // Servidor na Fly.io (api-dev.jolaju.shop). Outro: --dart-define=JOLAJU_API_URL=…
    defaultValue: 'https://api-dev.jolaju.shop',
  );

  static const bool requireLogin = bool.fromEnvironment(
    'JOLAJU_REQUIRE_LOGIN',
    // Para desligar em desenvolvimento: --dart-define=JOLAJU_REQUIRE_LOGIN=false
    defaultValue: true,
  );

  /// Guarda a sessão no cofre do sistema (Credential Manager / Keychain).
  ///
  /// No macOS em debug fica desligado por omissão: cada build muda a
  /// assinatura da app e o Keychain passa a pedir a palavra-passe do porta-
  /// -chaves. Aí a sessão vai para um ficheiro JSON na pasta de suporte.
  /// `--dart-define=JOLAJU_SECURE_STORAGE=true|false` força a escolha.
  static bool get useSecureStorage {
    const forced = bool.hasEnvironment('JOLAJU_SECURE_STORAGE');
    if (forced) return const bool.fromEnvironment('JOLAJU_SECURE_STORAGE');
    return !(kDebugMode && Platform.isMacOS);
  }

  /// Utilizador inicial, igual ao `bootstrap-admin` da API
  /// (`JOLAJU_ADMIN_USERNAME` / `JOLAJU_ADMIN_PASSWORD`). Existe nas duas bases
  /// de dados, por isso entra com ou sem ligação ao servidor.
  static const String bootstrapUsername = String.fromEnvironment(
    'JOLAJU_ADMIN_USERNAME',
    defaultValue: 'admin',
  );
  static const String bootstrapPassword = String.fromEnvironment(
    'JOLAJU_ADMIN_PASSWORD',
    defaultValue: 'admin123',
  );
  static const String bootstrapFullName = String.fromEnvironment(
    'JOLAJU_ADMIN_NAME',
    defaultValue: 'Administrador',
  );

  static const String apiPrefix = '/api/v1';

  /// Fuso oficial de apresentação. As datas são guardadas em UTC.
  static const String timezone = 'Africa/Luanda';
  static const String currencyCode = 'AOA';
  static const String locale = 'pt_AO';

  static const int outboxBatchSize = 50;
  // Generoso: um servidor a acordar pode levar ~1 minuto (a sincronização
  // corre em segundo plano; o trabalho fica sempre no computador).
  static const Duration apiTimeout = Duration(seconds: 90);
}
