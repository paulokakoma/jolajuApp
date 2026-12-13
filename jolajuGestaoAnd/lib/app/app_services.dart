import '../core/api/api_client.dart';
import '../core/auth/auth_service.dart';
import '../core/auth/session_controller.dart';
import '../core/config/app_config.dart';
import '../data/local/app_database.dart';
import '../data/local/local_store.dart';
import '../data/remote/gestao_api.dart';
import '../data/sync/outbox_sync.dart';

/// Dependências da app de gestão Android, criadas uma vez no arranque.
class AppServices {
  /// Normalmente criado por [create]; público para os testes.
  AppServices({
    required this.session,
    required this.api,
    required this.outbox,
    required this.database,
  });

  final SessionController session;
  final GestaoApi api;
  final OutboxSync outbox;
  final AppDatabase database;

  static Future<AppServices> create() async {
    final session = SessionController(
      authService: AuthService(baseUrl: AppConfig.apiBaseUrl),
      store: SecureSessionStore(),
    );
    await session.initialize();
    final database = AppDatabase();
    final api = GestaoApi(
      ApiClient(
        baseUrl: AppConfig.apiBaseUrl,
        tokenSource: session,
        deviceId: session.deviceId ?? 'android-gestao',
      ),
      LocalStore(database),
    );
    final outbox = OutboxSync(database: database, session: session, api: api);
    api.send = outbox.submit;
    outbox.start();
    return AppServices(
      session: session,
      api: api,
      outbox: outbox,
      database: database,
    );
  }
}
