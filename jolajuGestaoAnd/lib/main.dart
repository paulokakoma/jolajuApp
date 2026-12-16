import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_services.dart';
import 'core/auth/session_controller.dart';
import 'data/sync/outbox_sync.dart';

import 'core/theme/app_theme.dart';
import 'ui/session_gate.dart';
import 'ui/splash_screen.dart';

const _defaultSplashDuration = Duration(milliseconds: 1900);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_PT');
  // Os serviços (base local, API, sincronização) ficam acima do Navigator:
  // assim chegam a todos os ecrãs abertos por cima (Navigator.push) e aos
  // diálogos. Se falharem aqui, o SessionGate tenta outra vez e mostra o erro.
  AppServices? services;
  try {
    services = await AppServices.create();
  } catch (_) {
    services = null;
  }
  runApp(JolajuApp(services: services));
}

class JolajuApp extends StatelessWidget {
  const JolajuApp({
    super.key,
    this.welcomeStateStore,
    this.splashDuration = _defaultSplashDuration,
    this.services,
  });

  final WelcomeStateStore? welcomeStateStore;
  final Duration splashDuration;
  final AppServices? services;

  @override
  Widget build(BuildContext context) {
    final services = this.services;
    final app = _app();
    if (services == null) return app;
    return MultiProvider(
      providers: [
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider<SessionController>.value(
          value: services.session,
        ),
        ChangeNotifierProvider<OutboxSync>.value(value: services.outbox),
      ],
      child: app,
    );
  }

  Widget _app() {
    return MaterialApp(
      title: 'Jolaju Gestão',
      // Toda a app em português (calendários, botões e textos do sistema).
      locale: const Locale('pt', 'PT'),
      supportedLocales: const [Locale('pt', 'PT'), Locale('pt')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _AppStartup(
        welcomeStateStore:
            welcomeStateStore ?? SharedPreferencesWelcomeStateStore(),
        splashDuration: splashDuration,
      ),
    );
  }
}

abstract interface class WelcomeStateStore {
  Future<bool> hasCompletedWelcome();
  Future<void> completeWelcome();
}

class SharedPreferencesWelcomeStateStore implements WelcomeStateStore {
  static const _completedKey = 'onboarding.welcome.completed.v1';

  @override
  Future<bool> hasCompletedWelcome() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_completedKey) ?? false;
  }

  @override
  Future<void> completeWelcome() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_completedKey, true);
    if (!saved) {
      throw StateError('Não foi possível guardar a conclusão do onboarding.');
    }
  }
}

class _AppStartup extends StatefulWidget {
  const _AppStartup({
    required this.welcomeStateStore,
    required this.splashDuration,
  });

  final WelcomeStateStore welcomeStateStore;
  final Duration splashDuration;

  @override
  State<_AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<_AppStartup> {
  late Future<bool> _welcomeState;
  bool _splashFinished = false;
  bool _completedThisRun = false;

  @override
  void initState() {
    super.initState();
    _welcomeState = widget.welcomeStateStore.hasCompletedWelcome();
  }

  Future<void> _completeWelcome() async {
    await widget.welcomeStateStore.completeWelcome();
    if (!mounted) return;
    setState(() => _completedThisRun = true);
  }

  void _retryLoadingWelcomeState() {
    setState(() {
      _welcomeState = widget.welcomeStateStore.hasCompletedWelcome();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _welcomeState,
      builder: (context, snapshot) {
        if (!_splashFinished ||
            snapshot.connectionState != ConnectionState.done) {
          // Animação do kit de marca (images/julaju_marca/splash).
          return SplashScreen(
            onDone: () {
              if (mounted && !_splashFinished) {
                setState(() => _splashFinished = true);
              }
            },
          );
        }

        if (snapshot.hasError) {
          return _StartupErrorScreen(onRetry: _retryLoadingWelcomeState);
        }

        if (_completedThisRun || snapshot.data == true) {
          return const SessionGate();
        }

        return _WelcomeScreen(onContinue: _completeWelcome);
      },
    );
  }
}

class _WelcomeScreen extends StatefulWidget {
  const _WelcomeScreen({required this.onContinue});

  final Future<void> Function() onContinue;

  @override
  State<_WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<_WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _entry;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _entry = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onContinue();
    } on StateError {
      if (mounted) {
        setState(() {
          _error = 'Não foi possível guardar esta etapa. Tente novamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('welcome-screen'),
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: FadeTransition(
                opacity: _entry,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.08),
                    end: Offset.zero,
                  ).animate(_entry),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1A0A2540),
                              blurRadius: 30,
                              offset: Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          'assets/images/jolaju_logo.png',
                          width: 250,
                          fit: BoxFit.contain,
                          semanticLabel: 'Logótipo Jolaju',
                        ),
                      ),
                      const SizedBox(height: 38),
                      Text(
                        'Bem-vindo à Jolaju App',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Acompanhe a sua operação diária num só lugar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 20),
                        Text(
                          _error!,
                          key: const Key('welcome-error'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTheme.danger),
                        ),
                      ],
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('welcome-start'),
                          onPressed: _saving ? null : _continue,
                          child: _saving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Começar'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppTheme.danger, size: 42),
              const SizedBox(height: 12),
              const Text(
                'Não foi possível carregar o estado inicial.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
