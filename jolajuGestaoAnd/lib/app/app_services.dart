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
    // Conta criada ou com senha mudada aqui e ainda na fila: o servidor ainda
    // não a conhece, por isso uma recusa não quer dizer senha antiga.
    session.hasPendingAccount = (_) async {
      final rows = await (await database.database).rawQuery(
        "SELECT 1 FROM outbox WHERE status IN ('PENDENTE','ENVIADO') "
        "AND event_type IN ('COURIER_CREATED','COURIER_PASSWORD_RESET') LIMIT 1",
      );
      return rows.isNotEmpty;
    };
    outbox.start();
    return AppServices(
      session: session,
      api: api,
      outbox: outbox,
      database: database,
    );
  }
}
