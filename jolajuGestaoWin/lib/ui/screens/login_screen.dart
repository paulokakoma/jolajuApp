import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import 'onboarding_view.dart';

/// O que o ecrã de entrada mostra.
enum _Mode { checking, login, onboarding, needsInternet }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.popOnSuccess = false});

  /// Aberto por cima da app (ex.: para sincronizar): fecha-se após entrar.
  final bool popOnSuccess;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  _Mode _mode = _Mode.checking;

  /// Computador sem contas: o primeiro acesso é online.
  bool _firstAccess = false;

  @override
  void initState() {
    super.initState();
    if (widget.popOnSuccess) {
      _mode = _Mode.login;
    } else {
      _check();
    }
  }

  /// Computador novo: o servidor ainda não tem gestor → onboarding; já tem
  /// → entra-se com a conta (precisa de internet desta vez).
  Future<void> _check() async {
    setState(() => _mode = _Mode.checking);
    _Mode mode;
    var first = false;
    try {
      final needs = await context.read<AuthController>().needsOnboarding();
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
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await context.read<AuthController>().login(
      username: _usernameController.text,
      password: _passwordController.text,
    );
    if (ok && widget.popOnSuccess && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(JolajuSpacing.x8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(JolajuSpacing.x8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: JolajuRadius.allXxl,
                border: Border.all(color: tokens.borderSubtle),
                boxShadow: isDark ? null : JolajuShadows.level2,
              ),
              child: switch (_mode) {
                _Mode.checking => const Padding(
                  padding: EdgeInsets.all(JolajuSpacing.x8),
                  child: Center(child: CircularProgressIndicator()),
                ),
                _Mode.onboarding => const OnboardingView(),
                _Mode.needsInternet => _NeedsInternet(onRetry: _check),
                _Mode.login => _loginForm(context, auth),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _loginForm(BuildContext context, AuthController auth) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Image.asset(
              'assets/images/logo.png',
              width: 150,
              fit: BoxFit.contain,
              semanticLabel: 'Jolaju',
            ),
          ),
          const SizedBox(height: JolajuSpacing.x6),
          Text(
            'Iniciar sessão',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: tokens.textStrong,
            ),
          ),
          if (_firstAccess) ...[
            const SizedBox(height: JolajuSpacing.x2),
            Text(
              'Primeiro acesso neste computador: entre com a sua '
              'conta. Desta vez é preciso internet; depois funciona '
              'também sem ligação.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ],
          const SizedBox(height: JolajuSpacing.x5),
          if (auth.error != null) ...[
            Container(
              padding: const EdgeInsets.all(JolajuSpacing.x3),
              decoration: BoxDecoration(
                color: tokens.dangerContainer,
                borderRadius: JolajuRadius.allMd,
                border: Border.all(
                  color: tokens.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 20,
                    color: tokens.onDangerContainer,
                  ),
                  const SizedBox(width: JolajuSpacing.x2),
                  Expanded(
                    child: Text(
                      auth.error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.onDangerContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: JolajuSpacing.x4),
          ],
          TextFormField(
            key: const Key('login-username'),
            controller: _usernameController,
            autofocus: true,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Utilizador',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Indique o nome de utilizador.';
              }
              return null;
            },
          ),
          const SizedBox(height: JolajuSpacing.x4),
          TextFormField(
            key: const Key('login-password'),
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Palavra-passe',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscurePassword
                    ? 'Mostrar palavra-passe'
                    : 'Ocultar palavra-passe',
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Indique a palavra-passe.';
              }
              return null;
            },
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Align(
            alignment: Alignment.center,
            child: SizedBox(
              width: 180,
              child: FilledButton(
                key: const Key('login-submit'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: auth.busy ? null : _submit,
                child: auth.busy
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
            ),
          ),
        ],
      ),
    );
  }
}

class _NeedsInternet extends StatelessWidget {
  const _NeedsInternet({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/images/logo.png', width: 150),
        const SizedBox(height: JolajuSpacing.x6),
        Icon(Icons.wifi_off_rounded, size: 40, color: tokens.textMuted),
        const SizedBox(height: JolajuSpacing.x3),
        Text(
          'Ligue este computador à internet',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: JolajuSpacing.x2),
        Text(
          'É o primeiro acesso neste computador: a conta vem do servidor. '
          'Depois disso a app funciona também sem ligação.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        ),
        const SizedBox(height: JolajuSpacing.x5),
        FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Tentar outra vez'),
        ),
      ],
    );
  }
}
