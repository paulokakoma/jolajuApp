import 'package:material_ui/material_ui.dart';

import '../core/api/api_client.dart';
import '../core/api/api_error.dart';
import '../core/auth/auth_controller.dart';
import '../core/auth/session_store.dart';
import '../core/config/app_config.dart';
import '../data/local/app_database.dart';
import '../dev/demo_seed.dart';
import '../data/outbox/outbox_service.dart';
import '../data/repositories/offline_catalog.dart';
import '../data/repositories/bottle_repository.dart';
import '../data/repositories/client_repository.dart';
import '../data/repositories/dashboard_repository.dart';
import '../data/repositories/details_repository.dart';
import '../data/repositories/reports_repository.dart';
import '../data/repositories/delivery_repository.dart';
import '../data/repositories/finance_repository.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/user_repository.dart';
import '../data/repositories/whatsapp_repository.dart';
import '../data/sync/remote_change_applier.dart';
import '../data/sync/sync_service.dart';

class ThemeModeController extends ChangeNotifier {
  ThemeModeController({
    required this.settings,
    ThemeMode initial = ThemeMode.light,
  }) : _mode = initial;

  final SettingsRepository settings;
  ThemeMode _mode;

  static const String settingsKey = 'ui.theme_mode';

  ThemeMode get mode => _mode;

  Future<void> setMode(ThemeMode next) async {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    await settings.set(settingsKey, next.name);
  }

  Future<void> cycle() async {
    final next = switch (_mode) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
      ThemeMode.system => ThemeMode.light,
    };
    await setMode(next);
  }

  static ThemeMode parse(String? raw) {
    return switch (raw) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }
}

class SidebarController extends ChangeNotifier {
  SidebarController({required this.settings, bool initialCollapsed = false})
    : _collapsed = initialCollapsed;

  final SettingsRepository settings;
  bool _collapsed;

  static const String settingsKey = 'ui.sidebar_collapsed';

  bool get collapsed => _collapsed;

  Future<void> toggle() async {
    _collapsed = !_collapsed;
    notifyListeners();
    await settings.set(settingsKey, _collapsed ? 'true' : 'false');
  }
}

class AppDependencies {
  AppDependencies({
    required this.database,
    required this.settings,
    required this.outboxActor,
    required this.outbox,
    required this.api,
    required this.sessionStore,
    required this.auth,
    required this.users,
    required this.clients,
    required this.orders,
    required this.deliveries,
    required this.bottles,
    required this.finance,
    required this.dashboard,
    required this.details,
    required this.reports,
    required this.whatsapp,
    required this.catalog,
    required this.syncService,
    required this.sync,
    required this.themeMode,
    required this.sidebar,
  });

  final AppDatabase database;
  final SettingsRepository settings;
  final OutboxActor outboxActor;
  final OutboxService outbox;
  final ApiClient api;
  final SessionStore sessionStore;
  final AuthController auth;
  final UserRepository users;
  final ClientRepository clients;
  final OrderRepository orders;
  final DeliveryRepository deliveries;
  final BottleRepository bottles;
  final FinanceRepository finance;
  final DashboardRepository dashboard;
  final DetailsRepository details;
  final ReportsRepository reports;
  final WhatsAppRepository whatsapp;

  /// Planos, promoções, subscrições e garrafões (offline-first).
  final OfflineCatalog catalog;
  final SyncService syncService;
  final SyncController sync;
  final ThemeModeController themeMode;
  final SidebarController sidebar;

  static Future<AppDependencies> create({
    AppDatabase? databaseOverride,
    SessionStore? sessionStoreOverride,
    bool startSyncTimer = true,
  }) async {
    final database = databaseOverride ?? await AppDatabase.open();
    if (databaseOverride == null && AppConfig.demoSeed.isNotEmpty) {
      await _seedDemo(database);
    }
    final settings = SettingsRepository(database: database);
    final savedUrl = await settings.get(SettingsRepository.apiBaseUrlKey);
    final savedTheme = await settings.get(ThemeModeController.settingsKey);
    final savedSidebar = await settings.get(SidebarController.settingsKey);

    final outboxActor = OutboxActor();
    final outbox = OutboxService(database: database, actor: outboxActor);
    final api = ApiClient(
      // --dart-define=JOLAJU_API_URL manda (ex.: outro servidor); sem ele,
      // vale o endereço guardado neste computador.
      baseUrl:
          AppConfig.apiUrlDefined ||
              savedUrl == null ||
              savedUrl.trim().isEmpty ||
              // Antigo valor por omissão (servidor local): passa à Fly.io.
              savedUrl.trim() == 'http://localhost:8080'
          ? AppConfig.defaultApiBaseUrl
          : savedUrl.trim(),
      deviceId: 'windows-local',
    );
    final sessionStore = sessionStoreOverride ?? SessionStore();
    final users = UserRepository(database: database);
    final auth = AuthController(
      api: api,
      store: sessionStore,
      outboxActor: outboxActor,
      userRepository: users,
    );
    await users.ensureBootstrapUser(
      username: AppConfig.bootstrapUsername,
      password: AppConfig.bootstrapPassword,
      fullName: AppConfig.bootstrapFullName,
    );
    await auth.initialize();

    final clients = ClientRepository(database: database, outbox: outbox);
    final orders = OrderRepository(database: database, outbox: outbox);
    final deliveries = DeliveryRepository(database: database, outbox: outbox);
    final bottles = BottleRepository(database: database, outbox: outbox);
    final finance = FinanceRepository(database: database, outbox: outbox);
    final whatsapp = WhatsAppRepository(database: database, outbox: outbox);
    final catalog = OfflineCatalog(database: database, outbox: outbox);
    final syncService = SyncService(
      api: api,
      outbox: outbox,
      changes: RemoteChangeApplier(database: database),
      users: users,
      bottles: bottles,
    );
    final sync = SyncController(service: syncService)
      // Depois de cada sincronização, atualiza a cópia local do catálogo.
      ..afterSync = () async {
        await catalog.refreshFromServer(api);
        // Preços dos produtos (inclui a venda rápida), se nada estiver por
        // enviar daqui.
        if (!api.hasSession || await outbox.pendingCount() > 0) return;
        try {
          await settings.cacheProducts(await api.listProducts());
        } on ApiException {
          // Sem ligação: ficam os preços guardados.
        }
      };
    if (startSyncTimer) {
      sync.start();
    } else {
      await sync.refreshCounts();
    }

    return AppDependencies(
      database: database,
      settings: settings,
      outboxActor: outboxActor,
      outbox: outbox,
      api: api,
      sessionStore: sessionStore,
      auth: auth,
      users: users,
      clients: clients,
      orders: orders,
      deliveries: deliveries,
      bottles: bottles,
      finance: finance,
      dashboard: DashboardRepository(
        database: database,
        finance: finance,
        bottles: bottles,
      ),
      details: DetailsRepository(database: database),
      reports: ReportsRepository(database: database),
      whatsapp: whatsapp,
      catalog: catalog,
      syncService: syncService,
      sync: sync,
      themeMode: ThemeModeController(
        settings: settings,
        initial: ThemeModeController.parse(savedTheme),
      ),
      sidebar: SidebarController(
        settings: settings,
        initialCollapsed: savedSidebar == 'true',
      ),
    );
  }

  void dispose() {
    sync.dispose();
    auth.dispose();
    themeMode.dispose();
    sidebar.dispose();
  }

  /// Gera os dados de demonstração uma vez (ou sempre, com `reset`).
  static Future<void> _seedDemo(AppDatabase database) async {
    final rows = await database.db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [DemoSeeder.settingsKey],
      limit: 1,
    );
    final seeded =
        rows.isNotEmpty && rows.single['value'] == DemoSeeder.version;
    if (seeded && AppConfig.demoSeed != 'reset') return;
    final summary = await DemoSeeder(database).run();
    debugPrint(summary.toString());
  }
}
