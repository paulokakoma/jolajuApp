import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/auth/user_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../widgets/common.dart';
import 'settings_page.dart';

/// Equipa: uma conta de Gestor, uma de Operador e uma de Entregador.
/// Cada conta cria-se, altera-se e apaga-se aqui; fica no telemóvel e segue
/// pela fila de sincronização.
class CouriersPage extends StatefulWidget {
  const CouriersPage({super.key});

  @override
  State<CouriersPage> createState() => _CouriersPageState();
}

class _CouriersPageState extends State<CouriersPage> {
  int _revision = 0;

  static String _roleLabel(String role) =>
      role == 'OPERATOR' ? 'operador' : 'entregador';

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) {
        notify(context, done);
        // Contas: com internet seguem já para o servidor, para entrar logo
        // noutro aparelho; sem rede ficam na fila para a próxima vez.
        unawaited(context.read<AppServices>().outbox.sync());
      }
    } catch (error) {
      if (mounted) notify(context, errorText(error), error: true);
    }
    if (mounted) setState(() => _revision++);
  }

  Future<void> _edit(String role, [Json? courier]) async {
    final result = await showFormSheet<(String, String, String?)>(
      context,
      _CourierForm(courier: courier, role: role),
    );
    if (result == null || !mounted) return;
    final (name, username, password) = result;
    final services = context.read<AppServices>();
    await _run(
      () async {
        final id = await services.api.saveCourier(
          id: courier?.str('id'),
          fullName: name,
          username: username,
          password: password,
          role: role,
        );
        // O operador entra neste telemóvel mesmo sem ligação.
        if (courier == null && role == 'OPERATOR') {
          await services.session.rememberAccount(
            username,
            password!,
            UserProfile(
              id: id,
              username: username,
              fullName: name,
              roles: const {'OPERATOR'},
            ),
          );
        }
      },
      courier == null
          ? role == 'OPERATOR'
                ? 'Conta de operador de $name criada. Entra na Gestão com "$username".'
                : 'Conta de $name criada. Entra na app Entregador com "$username".'
          : 'Conta de $name atualizada.',
    );
  }

  Future<void> _password(Json courier) async {
    final result = await showFormSheet<String>(
      context,
      _PasswordForm(name: courier.str('fullName')),
    );
    if (result == null || !mounted) return;
    final services = context.read<AppServices>();
    await _run(() async {
      await services.api.resetCourierPassword(courier.str('id'), result);
      if (!GestaoApi.isCourier(courier)) {
        await services.session.rememberAccount(
          courier.str('username'),
          result,
          UserProfile(
            id: courier.str('id'),
            username: courier.str('username'),
            fullName: courier.str('fullName'),
            roles: const {'OPERATOR'},
          ),
        );
      }
    }, 'Palavra-passe de ${courier.str('fullName')} alterada.');
  }

  Future<void> _showPassword(Json courier) async {
    final api = context.read<AppServices>().api;
    try {
      final password = await api.revealPassword(courier.str('id'));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(courier.str('fullName', courier.str('username'))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Utilizador: ${courier.str('username')}'),
              const SizedBox(height: 8),
              SelectableText(
                'Palavra-passe: $password',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) notify(context, errorText(error), error: true);
    }
  }

  Future<void> _toggle(Json courier) async {
    final active = courier.str('status', 'ACTIVE') == 'ACTIVE';
    final api = context.read<AppServices>().api;
    await _run(
      () => api.setCourierActive(courier, !active),
      active
          ? '${courier.str('fullName')} desativado.'
          : '${courier.str('fullName')} reativado.',
    );
  }

  Future<void> _delete(Json courier) async {
    final name = courier.str('fullName', courier.str('username'));
    final ok = await confirmDelete(
      context,
      'Apagar a conta de $name?',
      'A conta deixa de entrar nas apps. As entregas e vendas que fez ficam.',
      label: 'Apagar conta',
    );
    if (!ok || !mounted) return;
    final api = context.read<AppServices>().api;
    await _run(
      () => api.deleteCourier(courier.str('id')),
      'Conta de $name apagada.',
    );
  }

  Future<void> _actions(String role, Json courier) async {
    final active = courier.str('status', 'ACTIVE') == 'ACTIVE';
    final choice = await pickAction(
      context,
      courier.str('fullName', courier.str('username')),
      [
        ('edit', 'Editar', Icons.edit_outlined, false),
        ('show', 'Ver palavra-passe', Icons.visibility_outlined, false),
        ('password', 'Mudar palavra-passe', Icons.password_outlined, false),
        (
          'toggle',
          active ? 'Desativar' : 'Reativar',
          active ? Icons.block : Icons.check_circle_outline,
          false,
        ),
        ('delete', 'Apagar', Icons.delete_outline, true),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'edit':
        await _edit(role, courier);
      case 'show':
        await _showPassword(courier);
      case 'password':
        await _password(courier);
      case 'toggle':
        await _toggle(courier);
      case 'delete':
        await _delete(courier);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    final manager = context.read<AppServices>().session.user;
    return AsyncView<List<Json>>(
      key: ValueKey(_revision),
      load: api.allCouriers,
      builder: (context, accounts, reload) {
        Json? of(String role) => accounts
            .where(
              (u) => (u['roles'] as List? ?? const ['COURIER']).contains(role),
            )
            .firstOrNull;

        Widget slot(String role, String title) {
          final account = of(role);
          if (account == null) {
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(title),
              subtitle: const Text('Sem conta'),
              trailing: FilledButton(
                onPressed: () => _edit(role),
                child: const Text('Criar conta'),
              ),
            );
          }
          final active = account.str('status', 'ACTIVE') == 'ACTIVE';
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('$title · ${account.str('fullName')}'),
            subtitle: Text(account.str('username')),
            trailing: StatusPill(
              active ? 'Ativo' : 'Inativo',
              tone: active ? Tone.success : Tone.neutral,
            ),
            onTap: () => _actions(role, account),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Gestor · ${manager?.fullName ?? ''}'),
                    subtitle: Text(manager?.username ?? ''),
                    trailing: TextButton(
                      onPressed: () => changeManagerPassword(context),
                      child: const Text('Palavra-passe'),
                    ),
                  ),
                  const Divider(height: 1),
                  slot('OPERATOR', 'Operador'),
                  const Divider(height: 1),
                  slot('COURIER', 'Entregador'),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CourierForm extends StatefulWidget {
  const _CourierForm({this.courier, required this.role});

  final Json? courier;
  final String role;

  @override
  State<_CourierForm> createState() => _CourierFormState();
}

class _CourierFormState extends State<_CourierForm> {
  late final _name = TextEditingController(
    text: widget.courier?.str('fullName') ?? '',
  );
  late final _username = TextEditingController(
    text: widget.courier?.str('username') ?? '',
  );
  final _password = TextEditingController();
  String? _error;

  bool get _creating => widget.courier == null;

  @override
  void dispose() {
    for (final c in [_name, _username, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final username = _username.text.trim().toLowerCase();
    if (name.isEmpty) {
      setState(() => _error = 'Indique o nome.');
      return;
    }
    if (!RegExp(r'^[a-z0-9._-]{3,60}$').hasMatch(username)) {
      setState(
        () => _error = 'Utilizador: 3 ou mais letras, números, ponto, hífen ou sublinhado.',
      );
      return;
    }
    if (_creating && _password.text.length < 6) {
      setState(
        () => _error = 'A palavra-passe tem de ter pelo menos 6 caracteres.',
      );
      return;
    }
    Navigator.pop(context, (name, username, _creating ? _password.text : null));
  }

  @override
  Widget build(BuildContext context) {
    final role = _CouriersPageState._roleLabel(widget.role);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _creating ? 'Conta de $role' : 'Editar conta de $role',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nome completo'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _username,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Utilizador (para entrar na app)',
          ),
        ),
        if (_creating) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Palavra-passe'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppTheme.danger)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _submit,
          child: Text(_creating ? 'Criar conta' : 'Guardar'),
        ),
      ],
    );
  }
}

class _PasswordForm extends StatefulWidget {
  const _PasswordForm({required this.name});

  final String name;

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> {
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Nova palavra-passe de ${widget.name}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Palavra-passe'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppTheme.danger)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            if (_password.text.length < 6) {
              setState(() => _error = 'Pelo menos 6 caracteres.');
              return;
            }
            Navigator.pop(context, _password.text);
          },
          child: const Text('Alterar'),
        ),
      ],
    );
  }
}
