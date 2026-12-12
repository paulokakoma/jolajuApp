import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/managed_user.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import 'courier_details_screen.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';
import '../widgets/table_scroll.dart';

/// Contas dos entregadores. O sistema tem um único gestor; aqui só se criam
/// e alteram as contas com que os entregadores entram na app Entregador.
///
/// As alterações são feitas no servidor (a conta tem de existir lá para o
/// entregador entrar). Sem ligação, mostra os entregadores guardados neste
/// computador, só para consulta.
class CouriersScreen extends StatefulWidget {
  const CouriersScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<CouriersScreen> createState() => _CouriersScreenState();
}

class _CouriersScreenState extends State<CouriersScreen> {
  List<ManagedUser> _couriers = const [];
  bool _loading = true;

  /// Lista vinda da base local (sem ligação ou sem sessão online).
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    setState(() => _loading = true);
    await context.read<AuthController>().tryGoOnline();
    if (!mounted) return;
    if (deps.api.hasSession) {
      try {
        final users = await deps.api.listUsers(role: UserRole.courier.code);
        await deps.users.upsertManaged(users);
        if (!mounted) return;
        setState(() {
          _couriers = users.where((u) => u.isCourier).toList();
          _offline = false;
          _loading = false;
        });
        return;
      } on ApiException {
        // Servidor indisponível: mostra o que está guardado localmente.
      }
    }
    final local = await deps.users.couriers();
    if (!mounted) return;
    setState(() {
      _couriers = local;
      _offline = true;
      _loading = false;
    });
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    try {
      await action();
      widget.onDataChanged();
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, success);
    } on ApiException catch (exception) {
      if (!mounted) return;
      showJolajuSnack(
        context,
        exception.message,
        icon: Icons.error_outline_rounded,
      );
    }
  }

  Future<void> _create() async {
    final result = await showDialog<_CourierForm>(
      context: context,
      builder: (_) => const _CourierDialog(),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.createUser(
        username: result.username,
        fullName: result.fullName,
        password: result.password!,
        roles: {UserRole.courier.code},
        email: result.email,
      ),
      'Conta de ${result.fullName} criada. Já pode entrar na app Entregador '
      'com "${result.username}".',
    );
  }

  Future<void> _edit(ManagedUser courier) async {
    final result = await showDialog<_CourierForm>(
      context: context,
      builder: (_) => _CourierDialog(courier: courier),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.updateUser(courier.id, fullName: result.fullName),
      'Conta de ${result.fullName} atualizada.',
    );
  }

  Future<void> _toggleActive(ManagedUser courier) async {
    if (courier.active) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Desativar ${courier.fullName}?',
        message:
            'Deixa de conseguir entrar na app Entregador e de aparecer em '
            '"Atribuir entrega". As entregas que já fez mantêm-se no histórico.',
        confirmLabel: 'Desativar entregador',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.updateUser(courier.id, active: !courier.active),
      courier.active
          ? '${courier.fullName} desativado.'
          : '${courier.fullName} reativado.',
    );
  }

  Future<void> _resetPassword(ManagedUser courier) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _PasswordDialog(name: courier.fullName),
    );
    if (password == null || !mounted) return;
    final api = context.read<AppDependencies>().api;
    await _run(
      () => api.resetUserPassword(courier.id, password),
      'Palavra-passe de ${courier.fullName} alterada.',
    );
  }

  /// Entregador aberto na página de detalhes (dentro deste ecrã).
  ManagedUser? _opened;

  @override
  Widget build(BuildContext context) {
    final opened = _opened;
    if (opened != null) {
      return CourierDetailsScreen(
        courier: opened,
        onBack: () => setState(() => _opened = null),
      );
    }
    final active = _couriers.where((c) => c.active).length;
    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SectionCard(
              title: 'Entregadores',
              subtitle: _couriers.isEmpty
                  ? 'Contas para entrar na app Entregador'
                  : '$active ${active == 1 ? 'ativo' : 'ativos'} · '
                        '${_couriers.length} no total',
              trailing: FilledButton.icon(
                // Criar conta precisa do servidor: sem ele, o botão fica
                // inativo, sem avisos.
                onPressed: _offline || _loading ? null : _create,
                icon: const Icon(Icons.person_add_alt_outlined, size: 18),
                label: const Text('Novo entregador'),
              ),
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 4)
                  : _couriers.isEmpty
                  ? EmptyState(
                      icon: Icons.badge_outlined,
                      title: 'Ainda não há entregadores',
                      message:
                          'Crie uma conta para cada entregador. É com ela que '
                          'entra na app Entregador e recebe as entregas.',
                      actionLabel: _offline ? null : 'Novo entregador',
                      onAction: _offline ? null : _create,
                    )
                  : TableScroll(
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: const [
                          DataColumn(label: Text('NOME')),
                          DataColumn(label: Text('NOME DE ACESSO')),
                          DataColumn(label: Text('ESTADO')),
                          DataColumn(label: Text('')),
                        ],
                        rows: [
                          for (final c in _couriers)
                            DataRow(
                              onSelectChanged: (_) =>
                                  setState(() => _opened = c),
                              cells: [
                                DataCell(Text(c.fullName)),
                                DataCell(
                                  Text(
                                    c.username,
                                    style: JolajuTypography.code(
                                      Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  StatusChip(
                                    label: c.active ? 'Ativo' : 'Desativado',
                                    tone: c.active
                                        ? SemanticTone.success
                                        : SemanticTone.neutral,
                                    icon: c.active
                                        ? Icons.check_circle_outline
                                        : Icons.block,
                                  ),
                                ),
                                DataCell(
                                  _offline
                                      ? const SizedBox.shrink()
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            TextButton(
                                              onPressed: () => _edit(c),
                                              child: const Text('Editar'),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  _resetPassword(c),
                                              child: const Text(
                                                'Mudar palavra-passe',
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () => _toggleActive(c),
                                              child: Text(
                                                c.active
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

class _CourierForm {
  const _CourierForm({
    required this.username,
    required this.fullName,
    this.password,
    this.email,
  });

  final String username;
  final String fullName;
  final String? password;
  final String? email;
}

class _CourierDialog extends StatefulWidget {
  const _CourierDialog({this.courier});

  /// Entregador a editar; `null` cria um novo.
  final ManagedUser? courier;

  @override
  State<_CourierDialog> createState() => _CourierDialogState();
}

class _CourierDialogState extends State<_CourierDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.courier?.fullName ?? '',
  );
  late final _username = TextEditingController(
    text: widget.courier?.username ?? '',
  );
  final _password = TextEditingController();
  final _email = TextEditingController();

  bool get _creating => widget.courier == null;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      _CourierForm(
        username: _username.text.trim().toLowerCase(),
        fullName: _name.text.trim(),
        password: _creating ? _password.text : null,
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        _creating ? 'Novo entregador' : 'Editar ${widget.courier!.fullName}',
      ),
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
                  helperText: 'Usado para entrar na app Entregador.',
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_creating ? 'Criar entregador' : 'Guardar alterações'),
        ),
      ],
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.name});

  final String name;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Mudar palavra-passe de ${widget.name}?'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: TextFormField(
            controller: _password,
            autofocus: true,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Nova palavra-passe *',
              helperText: 'Mínimo 6 caracteres.',
            ),
            validator: (v) =>
                (v ?? '').length < 6 ? 'Mínimo 6 caracteres.' : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_password.text);
            }
          },
          child: const Text('Mudar palavra-passe'),
        ),
      ],
    );
  }
}
