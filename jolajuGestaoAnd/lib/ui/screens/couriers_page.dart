import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/auth/user_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../widgets/common.dart';

/// Contas de entregadores e operadores: criar, editar, desativar e mudar a
/// palavra-passe.
/// Fica no telemóvel e segue pela fila de sincronização.
class CouriersPage extends StatefulWidget {
  const CouriersPage({super.key});

  @override
  State<CouriersPage> createState() => _CouriersPageState();
}

class _CouriersPageState extends State<CouriersPage> {
  int _revision = 0;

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

  Future<void> _edit([Json? courier]) async {
    final result = await showFormSheet<(String, String, String?, String)>(
      context,
      _CourierForm(courier: courier),
    );
    if (result == null || !mounted) return;
    final (name, username, password, role) = result;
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

  Future<void> _actions(Json courier) async {
    final active = courier.str('status', 'ACTIVE') == 'ACTIVE';
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.password_outlined),
              title: const Text('Mudar palavra-passe'),
              onTap: () => Navigator.pop(context, 'password'),
            ),
            ListTile(
              leading: Icon(active ? Icons.block : Icons.check_circle_outline),
              title: Text(active ? 'Desativar' : 'Reativar'),
              onTap: () => Navigator.pop(context, 'toggle'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'edit':
        await _edit(courier);
      case 'password':
        await _password(courier);
      case 'toggle':
        await _toggle(courier);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Conta'),
      ),
      body: AsyncView<List<Json>>(
        key: ValueKey(_revision),
        load: api.allCouriers,
        builder: (context, couriers, reload) {
          if (couriers.isEmpty) {
            return const MessageView(
              icon: Icons.delivery_dining_outlined,
              title: 'Ainda não há contas',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  children: [
                    for (final c in couriers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.str('fullName', c.str('username'))),
                        subtitle: Text(
                          '${c.str('username')} · '
                          '${GestaoApi.isCourier(c) ? 'Entregador' : 'Operador'}',
                        ),
                        trailing: StatusPill(
                          c.str('status', 'ACTIVE') == 'ACTIVE'
                              ? 'Ativo'
                              : 'Inativo',
                          tone: c.str('status', 'ACTIVE') == 'ACTIVE'
                              ? Tone.success
                              : Tone.neutral,
                        ),
                        onTap: () => _actions(c),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CourierForm extends StatefulWidget {
  const _CourierForm({this.courier});

  final Json? courier;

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
  String _role = 'COURIER';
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
    if (_creating) {
      if (!RegExp(r'^[a-z0-9._-]{3,60}$').hasMatch(username)) {
        setState(
          () => _error = 'Utilizador: 3 ou mais letras, números, ponto, hífen ou sublinhado.',
        );
        return;
      }
      if (_password.text.length < 6) {
        setState(
          () => _error = 'A palavra-passe tem de ter pelo menos 6 caracteres.',
        );
        return;
      }
    }
    Navigator.pop(context, (
      name,
      username,
      _creating ? _password.text : null,
      _role,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _creating ? 'Nova conta' : 'Editar conta',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        if (_creating) ...[
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'COURIER', label: Text('Entregador')),
              ButtonSegment(value: 'OPERATOR', label: Text('Operador')),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nome completo'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _username,
          enabled: _creating,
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
