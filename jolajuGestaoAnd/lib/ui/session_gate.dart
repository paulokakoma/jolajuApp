import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_services.dart';
import '../core/api/api_error.dart';
import '../core/auth/session_controller.dart';
import '../core/theme/app_theme.dart';
import '../data/sync/outbox_sync.dart';
import 'home_shell.dart';
import 'screens/operator_screen.dart';
import 'widgets/common.dart';

/// Cria os serviços, disponibiliza-os e decide entre login e a app.
class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  late final Future<AppServices> _services = AppServices.create();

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
              child: !session.isLoggedIn || session.isDemo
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
        (r) => const {'ADMIN', 'MANAGER', 'FINANCE', 'WAREHOUSE'}.contains(r),
      )) {
        await session.logout();
        setState(
          () => _error =
              'Esta conta é de entregador. Use a app Jolaju Entregador.',
        );
        return;
      }
      context.read<OutboxSync>().sync();
    } on ApiException {
      // Com ou sem internet, a única mensagem de erro do login.
      setState(() => _error = SessionController.wrongCredentials);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<SessionController>().isBusy;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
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
                  const Text(
                    'Use a conta criada pela administração.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.textSecondary),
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
                    child: _error == null
                        ? const SizedBox(height: 16)
                        : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              _error!,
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
            ),
          ),
        ),
      ),
    );
  }
}
