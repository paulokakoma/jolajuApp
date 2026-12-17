import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app/app_dependencies.dart';
import 'core/auth/auth_controller.dart';
import 'core/config/app_config.dart';
import 'core/state/local_data_revision.dart';
import 'core/theme/jolaju_theme.dart';
import 'data/local/app_database.dart';
import 'data/sync/sync_service.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/operator_screen.dart';
import 'ui/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDesktopDatabaseFactory();
  await initializeDateFormatting('pt_PT');
  final dependencies = await AppDependencies.create();
  runApp(JolajuGestaoWinApp(dependencies: dependencies));
}

class JolajuGestaoWinApp extends StatelessWidget {
  const JolajuGestaoWinApp({
    super.key,
    required this.dependencies,
    this.requireLogin,
  });

  final AppDependencies dependencies;
  final bool? requireLogin;

  @override
  Widget build(BuildContext context) {
    final loginRequired = requireLogin ?? AppConfig.requireLogin;
    return MultiProvider(
      providers: [
        Provider<AppDependencies>.value(value: dependencies),
        ChangeNotifierProvider<AuthController>.value(value: dependencies.auth),
        ChangeNotifierProvider<SyncController>.value(value: dependencies.sync),
        ChangeNotifierProvider<ThemeModeController>.value(
          value: dependencies.themeMode,
        ),
        ChangeNotifierProvider<SidebarController>.value(
          value: dependencies.sidebar,
        ),
        ChangeNotifierProvider<LocalDataRevision>.value(
          value: dependencies.localDataRevision,
        ),
      ],
      child: Consumer2<ThemeModeController, AuthController>(
        builder: (context, themeMode, auth, _) {
          return MaterialApp(
            // Toda a app em português (calendários, meses, botões do sistema).
            locale: const Locale('pt', 'PT'),
            supportedLocales: const [Locale('pt', 'PT'), Locale('pt')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            // Nunca encolher abaixo do tamanho mínimo: se a janela ficar
            // menor (ex.: escala do Windows), o conteúdo passa a ter scroll.
            builder: (context, child) => _MinimumSize(child: child!),
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: JolajuTheme.desktopDensity(JolajuTheme.light()),
            darkTheme: JolajuTheme.desktopDensity(JolajuTheme.dark()),
            themeMode: themeMode.mode,
            home: !auth.initialized
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : loginRequired && !auth.isAuthenticated
                ? const LoginScreen()
                : auth.user?.isOperator ?? false
                ? const OperatorScreen()
                : const AppShell(),
          );
        },
      ),
    );
  }
}

class _MinimumSize extends StatelessWidget {
  const _MinimumSize({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const minWidth = JolajuSizes.minWindowWidth;
        const minHeight = JolajuSizes.minWindowHeight;
        if (constraints.maxWidth >= minWidth &&
            constraints.maxHeight >= minHeight) {
          return child;
        }
        final width = constraints.maxWidth < minWidth
            ? minWidth
            : constraints.maxWidth;
        final height = constraints.maxHeight < minHeight
            ? minHeight
            : constraints.maxHeight;
        return SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: width, height: height, child: child),
          ),
        );
      },
    );
  }
}
