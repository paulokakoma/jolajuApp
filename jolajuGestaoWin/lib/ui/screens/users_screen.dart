import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/managed_user.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/status_chip.dart';
import '../widgets/sync_actions.dart';
import '../widgets/table_scroll.dart';

/// Contas da equipa: entregadores, gestores, financeiro e armazém.
///
/// As alterações são feitas diretamente no servidor (exigem ligação e sessão),
/// porque uma conta nova tem de existir antes de o entregador poder entrar.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<ManagedUser> _users = const [];
  bool _loading = true;
  String? _error;
  bool _needsLogin = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final deps = context.read<AppDependencies>();
    setState(() {
      _loading = true;
      _error = null;
      _needsLogin = !deps.api.hasSession;
    });
    if (!deps.api.hasSession) {
      setState(() => _loading = false);
      return;
    }
    try {
      final users = await deps.api.listUsers();
      await deps.users.upsertManaged(users);
      if (!mounted) return;
      setState(() {
        _users = users;
        _loading = false;
      });
    } on ApiException catch (exception) {
      if (!mounted) return;
      setState(() {
        _error = exception.isNetworkError
            ? 'Sem ligação ao servidor. A gestão de contas precisa de internet.'
            : exception.message;
        _loading = false;
      });
    }
  }

  Future<void> _login() async {
    if (await showLoginForSync(context) && mounted) await _load();
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    try {
      await action();
      widget.onDataChanged();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
    } on ApiException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(exception.message)));
    }
  }

  Future<void> _create() async {
    final result = await showDialog<_UserForm>(
      context: context,
      builder: (_) => const _UserDialog(),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.createUser(
        username: result.username,
        fullName: result.fullName,
        password: result.password!,
        roles: result.roles,
        email: result.email,
      ),
      'Conta de ${result.fullName} criada. Já pode entrar com "${result.username}".',
    );
  }

  Future<void> _edit(ManagedUser user) async {
    final result = await showDialog<_UserForm>(
      context: context,
      builder: (_) => _UserDialog(user: user),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.updateUser(
        user.id,
        fullName: result.fullName,
        roles: result.roles,
      ),
      'Conta de ${result.fullName} atualizada.',
    );
  }

  Future<void> _toggleActive(ManagedUser user) async {
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.updateUser(user.id, active: !user.active),
      user.active
          ? '${user.fullName} desativado: deixa de conseguir entrar.'
          : '${user.fullName} reativado.',
    );
  }

  Future<void> _resetPassword(ManagedUser user) async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text('Nova palavra-passe — ${user.fullName}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Palavra-passe (mínimo 6 caracteres)',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.length >= 6) {
                Navigator.of(dialogContext).pop(controller.text);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.resetUserPassword(user.id, password),
      'Palavra-passe de ${user.fullName} alterada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Contas da equipa. Os entregadores entram na app Entregador '
                  'com o nome de acesso e a palavra-passe definidos aqui.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              FilledButton.icon(
                onPressed: _needsLogin || _loading ? null : _create,
                icon: const Icon(Icons.person_add_alt_outlined, size: 18),
                label: const Text('Nova conta'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Expanded(
            child: SectionCard(
              title: 'Utilizadores',
              subtitle: _users.isEmpty ? null : '${_users.length} conta(s)',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _needsLogin
                  ? EmptyState(
                      icon: Icons.lock_outline,
                      title: 'Inicie sessão para gerir contas',
                      message: 'A criação e alteração de contas é feita diretamente no servidor.',
                      actionLabel: 'Iniciar sessão',
                      onAction: _login,
                    )
                  : _error != null
                  ? EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Não foi possível carregar as contas',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      onAction: _load,
                    )
                  : TableScroll(
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('NOME')),
                          DataColumn(label: Text('ACESSO')),
                          DataColumn(label: Text('PERFIS')),
                          DataColumn(label: Text('ESTADO')),
                          DataColumn(label: Text('')),
                        ],
                        rows: [
                          for (final user in _users)
                            DataRow(
                              cells: [
                                DataCell(Text(user.fullName)),
                                DataCell(Text(user.username)),
                                DataCell(Text(user.rolesLabel)),
                                DataCell(
                                  StatusChip(
                                    label: user.active ? 'Ativo' : 'Desativado',
                                    tone: user.active
                                        ? SemanticTone.success
                                        : SemanticTone.neutral,
                                    icon: user.active
                                        ? Icons.check_circle_outline
                                        : Icons.block,
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton(
                                        onPressed: () => _edit(user),
                                        child: const Text('Editar'),
                                      ),
                                      TextButton(
                                        onPressed: () => _resetPassword(user),
                                        child: const Text('Palavra-passe'),
                                      ),
                                      TextButton(
                                        onPressed: () => _toggleActive(user),
                                        child: Text(
                                          user.active
                                              ? 'Desativar'
                                              : 'Reativar',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserForm {
  const _UserForm({
    required this.username,
    required this.fullName,
    required this.roles,
    this.password,
    this.email,
  });

  final String username;
  final String fullName;
  final Set<String> roles;
  final String? password;
  final String? email;
}

class _UserDialog extends StatefulWidget {
  const _UserDialog({this.user});

  /// Conta a editar; `null` cria uma nova.
  final ManagedUser? user;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.fullName ?? '');
  late final _username = TextEditingController(
    text: widget.user?.username ?? '',
  );
  final _password = TextEditingController();
  final _email = TextEditingController();
  late Set<String> _roles = {...?widget.user?.roles};
  String? _rolesError;

  bool get _creating => widget.user == null;

  @override
  void initState() {
    super.initState();
    if (_creating) _roles = {UserRole.courier.code};
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final valid = _formKey.currentState?.validate() ?? false;
    setState(
      () =>
          _rolesError = _roles.isEmpty ? 'Escolha pelo menos um perfil.' : null,
    );
    if (!valid || _roles.isEmpty) return;
    Navigator.of(context).pop(
      _UserForm(
        username: _username.text.trim().toLowerCase(),
        fullName: _name.text.trim(),
        roles: _roles,
        password: _creating ? _password.text : null,
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(_creating ? 'Nova conta' : 'Editar ${widget.user!.fullName}'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome completo *'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique o nome.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _username,
                enabled: _creating,
                decoration: const InputDecoration(
                  labelText: 'Nome de acesso *',
                  hintText: 'ex.: joao.manuel',
                ),
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (value.length < 3) return 'Mínimo 3 caracteres.';
                  if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(value)) {
                    return 'Use letras, números, ponto, hífen ou sublinhado.';
                  }
                  return null;
                },
              ),
              if (_creating) ...[
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Palavra-passe inicial *',
                  ),
                  validator: (v) =>
                      (v ?? '').length < 6 ? 'Mínimo 6 caracteres.' : null,
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(
                    labelText: 'Email (opcional)',
                  ),
                ),
              ],
              const SizedBox(height: JolajuSpacing.x4),
              Text('Perfis', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: JolajuSpacing.x2),
              Wrap(
                spacing: JolajuSpacing.x2,
                runSpacing: JolajuSpacing.x2,
                children: [
                  for (final role in UserRole.values)
                    FilterChip(
                      label: Text(role.label),
                      selected: _roles.contains(role.code),
                      onSelected: (on) => setState(() {
                        on ? _roles.add(role.code) : _roles.remove(role.code);
                      }),
                    ),
                ],
              ),
              if (_rolesError != null) ...[
                const SizedBox(height: JolajuSpacing.x1),
                Text(_rolesError!, style: TextStyle(color: tokens.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_creating ? 'Criar conta' : 'Guardar'),
        ),
      ],
    );
  }
}
