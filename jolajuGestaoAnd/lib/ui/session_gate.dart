import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_services.dart';
import '../core/api/api_error.dart';
import '../core/auth/session_controller.dart';
import '../core/theme/app_theme.dart';
import '../data/sync/outbox_sync.dart';
import 'home_shell.dart';
import 'screens/onboarding_view.dart';
import 'screens/operator_screen.dart';
import 'widgets/common.dart';

/// Cria os serviços, disponibiliza-os e decide entre login e a app.
class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  // Normalmente já criados em main() (acima do Navigator); senão, cria aqui.
  late final Future<AppServices> _services = () {
    final existing = context.read<AppServices?>();
    return existing != null ? Future.value(existing) : AppServices.create();
  }();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _services,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: MessageView(
                icon: Icons.error_outline,
                title: 'Não foi possível iniciar a app',
                message: '${snapshot.error}',
              ),
            ),
          );
        }
        final services = snapshot.data;
        if (services == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return MultiProvider(
          providers: [
            Provider<AppServices>.value(value: services),
            ChangeNotifierProvider<SessionController>.value(
              value: services.session,
            ),
            ChangeNotifierProvider<OutboxSync>.value(value: services.outbox),
          ],
          child: Consumer<SessionController>(
            builder: (context, session, _) => AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              child: !session.isLoggedIn
                  ? const LoginScreen(key: ValueKey('login'))
                  : session.user?.isOperator ?? false
                  ? const OperatorScreen(key: ValueKey('operator'))
                  : const HomeShell(key: ValueKey('home')),
            ),
          ),
        );
      },
    );
  }
}

/// O que o ecrã de entrada mostra.
enum _Mode { checking, login, onboarding, needsInternet }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;
  _Mode _mode = _Mode.checking;

  /// Telemóvel sem contas: o primeiro acesso é online.
  bool _firstAccess = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  /// Telemóvel novo: o servidor ainda não tem gestor → onboarding; já tem →
  /// entra-se com a conta (precisa de internet desta vez).
  Future<void> _check() async {
    setState(() => _mode = _Mode.checking);
    _Mode mode;
    var first = false;
    try {
      final needs = await context.read<SessionController>().needsOnboarding();
      first = needs != null;
      mode = needs == true ? _Mode.onboarding : _Mode.login;
    } catch (_) {
      mode = _Mode.needsInternet;
    }
    if (mounted) {
      setState(() {
        _mode = mode;
        _firstAccess = first;
      });
    }
  }

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_user.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = SessionController.wrongCredentials);
      return;
    }
    setState(() => _error = null);
    final session = context.read<SessionController>();
    try {
      await session.login(
        username: _user.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      final roles = session.user?.roles ?? const <String>{};
      if (!roles.any(
        (r) => const {
          'ADMIN',
          'MANAGER',
          'FINANCE',
          'WAREHOUSE',
          'OPERATOR',
        }.contains(r),
      )) {
        await session.logout();
        setState(
          () => _error =
              'Esta conta é de entregador. Use a app Jolaju Entregador.',
        );
        return;
      }
    } on ApiException {
      // Com ou sem internet, a única mensagem de erro do login.
      setState(() => _error = SessionController.wrongCredentials);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final busy = session.isBusy;
    final sessionError = session.errorMessage;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: switch (_mode) {
                _Mode.checking => const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
                _Mode.onboarding => const OnboardingView(),
                _Mode.needsInternet => _needsInternet(),
                _Mode.login => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.asset(
                      'assets/branding/logo.png',
                      height: 110,
                      semanticLabel: 'Jolaju',
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Entrar na gestão',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _firstAccess
                          ? 'Primeiro acesso neste telemóvel: entre com a sua '
                                'conta. Desta vez é preciso internet; depois '
                                'funciona também sem ligação.'
                          : 'Use a conta criada pela administração.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _user,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Nome de acesso',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: _obscure,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Palavra-passe',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: Motion.of(context, Motion.quick),
                      child: (_error ?? sessionError) == null
                          ? const SizedBox(height: 16)
                          : Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                (_error ?? sessionError)!,
                                style: const TextStyle(color: AppTheme.danger),
                              ),
                            ),
                    ),
                    FilledButton(
                      onPressed: busy ? null : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Entrar'),
                    ),
                  ],
                ),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _needsInternet() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Image.asset('assets/branding/logo.png', height: 110),
      const SizedBox(height: 24),
      const Icon(
        Icons.wifi_off_rounded,
        size: 40,
        color: AppTheme.textSecondary,
      ),
      const SizedBox(height: 12),
      const Text(
        'Ligue o telemóvel à internet',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      const Text(
        'É o primeiro acesso neste telemóvel: a conta vem do servidor. '
        'Depois disso a app funciona também sem ligação.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppTheme.textSecondary),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: _check,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Tentar outra vez'),
      ),
    ],
  );
}
