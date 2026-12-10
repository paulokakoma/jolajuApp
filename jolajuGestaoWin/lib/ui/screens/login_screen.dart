import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';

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
              child: Form(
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
