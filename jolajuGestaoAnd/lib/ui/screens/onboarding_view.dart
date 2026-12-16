import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/session_controller.dart';
import '../../core/theme/app_theme.dart';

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
    final error = await context.read<SessionController>().completeSetup(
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
    if (!_started) {
      return Column(
        key: const ValueKey('welcome'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Image.asset('assets/branding/logo.png', height: 110),
          const SizedBox(height: 24),
          Text(
            'Bem-vindo à Jolaju Gestão',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Vamos criar a conta do gestor: o nome, o utilizador e a '
            'palavra-passe com que vai entrar. É feito uma só vez; os outros '
            'telemóveis e computadores usam esta conta.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 28),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => setState(() => _started = true),
            child: const Text('Começar'),
          ),
        ],
      );
    }
    return Form(
      key: _form,
      child: Column(
        key: const ValueKey('form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Conta do gestor',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Guarde bem estes dados: são os do gestor em todos os aparelhos.',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nome completo',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (v) =>
                (v ?? '').trim().length < 2 ? 'Indique o seu nome.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _username,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Utilizador',
              helperText: 'Letras, números, ponto ou hífen (sem espaços).',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) => _usernamePattern.hasMatch((v ?? '').trim())
                ? null
                : 'De 3 a 60 caracteres: letras, números, . _ -',
          ),
          const SizedBox(height: 12),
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
            validator: (v) =>
                (v ?? '').length < 8 ? 'Use pelo menos 8 caracteres.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _confirm,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Repetir a palavra-passe',
              prefixIcon: Icon(Icons.lock_outline),
            ),
            validator: (v) =>
                v != _password.text ? 'As palavras-passe não coincidem.' : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppTheme.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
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
    );
  }
}
