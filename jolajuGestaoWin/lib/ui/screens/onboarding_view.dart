import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';

/// Configuração inicial: a primeira instalação define o nome, o utilizador
/// e a palavra-passe do gestor. Só aparece enquanto o servidor não tiver o
/// gestor configurado.
class OnboardingView extends StatefulWidget {
  const OnboardingView({super.key});

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _started = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  static final _usernamePattern = RegExp(r'^[A-Za-z0-9._-]{3,60}$');

  @override
  void dispose() {
    for (final c in [_name, _username, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await context.read<AuthController>().completeSetup(
      fullName: _name.text,
      username: _username.text,
      password: _password.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: !_started
          ? Column(
              key: const ValueKey('welcome'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/images/logo.png', width: 160),
                const SizedBox(height: JolajuSpacing.x6),
                Text(
                  'Bem-vindo à Jolaju Gestão',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: tokens.textStrong,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Text(
                  'Vamos criar a conta do gestor: o nome, o utilizador e a '
                  'palavra-passe com que vai entrar. É feito uma só vez; os '
                  'outros computadores e telemóveis usam esta conta.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x6),
                SizedBox(
                  width: 200,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => setState(() => _started = true),
                    child: const Text('Começar'),
                  ),
                ),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                key: const ValueKey('form'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Conta do gestor',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: tokens.textStrong,
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x2),
                  Text(
                    'Guarde bem estes dados: são os do gestor em todos os '
                    'aparelhos.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x5),
                  if (_error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(JolajuSpacing.x3),
                      decoration: BoxDecoration(
                        color: tokens.dangerContainer,
                        borderRadius: JolajuRadius.allMd,
                      ),
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.onDangerContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: JolajuSpacing.x4),
                  ],
                  TextFormField(
                    controller: _name,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nome completo',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (v) => (v ?? '').trim().length < 2
                        ? 'Indique o seu nome.'
                        : null,
                  ),
                  const SizedBox(height: JolajuSpacing.x4),
                  TextFormField(
                    controller: _username,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Utilizador',
                      helperText:
                          'Letras, números, ponto ou hífen (sem espaços).',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) =>
                        _usernamePattern.hasMatch((v ?? '').trim())
                        ? null
                        : 'De 3 a 60 caracteres: letras, números, . _ -',
                  ),
                  const SizedBox(height: JolajuSpacing.x4),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Palavra-passe',
                      helperText: 'Pelo menos 8 caracteres.',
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
                    validator: (v) => (v ?? '').length < 8
                        ? 'Use pelo menos 8 caracteres.'
                        : null,
                  ),
                  const SizedBox(height: JolajuSpacing.x4),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Repetir a palavra-passe',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (v) => v != _password.text
                        ? 'As palavras-passe não coincidem.'
                        : null,
                  ),
                  const SizedBox(height: JolajuSpacing.x6),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Criar conta e entrar'),
                  ),
                ],
              ),
            ),
    );
  }
}
