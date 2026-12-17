import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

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
/// Offline-first: cada alteração fica neste computador e segue pela fila de
/// sincronização; o entregador entra na app depois de a conta chegar ao
/// servidor.
class CouriersScreen extends StatefulWidget {
  const CouriersScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<CouriersScreen> createState() => _CouriersScreenState();
}

class _CouriersScreenState extends State<CouriersScreen> {
  List<ManagedUser> _couriers = const [];

  /// Filtro da lista: todos, só entregadores ou só operadores.
  UserRole? _filter;

  bool _matches(ManagedUser u) => switch (_filter) {
    UserRole.operator => u.isOperator,
    UserRole.courier => u.isCourier,
    _ => true,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    // Offline-first: mostra já as contas guardadas neste computador.
    final local = await deps.users.staff();
    if (!mounted) return;
    setState(() {
      _couriers = local;
      _loading = false;
    });
    unawaited(_refreshFromServer());
  }

  /// Em segundo plano: traz as contas do servidor para a base local.
  Future<void> _refreshFromServer() async {
    final deps = context.read<AppDependencies>();
    final auth = context.read<AuthController>();
    if (!await auth.tryGoOnline() || !deps.api.hasSession) return;
    try {
      await deps.users.upsertManaged(await deps.api.listUsers());
    } on ApiException {
      return;
    }
    final local = await deps.users.staff();
    if (mounted) setState(() => _couriers = local);
  }

  /// Guarda já no computador e envia o evento pela fila (sem depender de rede).
  Future<void> _queue(
    ManagedUser courier,
    String eventType,
    Map<String, dynamic> payload,
  ) async {
    final deps = context.read<AppDependencies>();
    await deps.database.db.transaction((txn) async {
      await deps.outbox.enqueue(
        txn,
        eventType: eventType,
        aggregateType: 'USER',
        aggregateId: courier.id,
        payload: {'user_id': courier.id, ...payload},
      );
    });
    await deps.users.upsertManaged([courier]);
    // Contas: com internet seguem já para o servidor, para o entregador ou
    // operador conseguirem entrar logo noutro aparelho. Sem rede ficam na
    // fila e seguem na próxima sincronização.
    unawaited(deps.sync.syncNow());
  }

  ManagedUser _with(ManagedUser c, {String? fullName, bool? active}) =>
      ManagedUser(
        id: c.id,
        username: c.username,
        fullName: fullName ?? c.fullName,
        roles: c.roles,
        active: active ?? c.active,
        email: c.email,
      );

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
    final courier = ManagedUser(
      id: const Uuid().v4(),
      username: result.username.trim().toLowerCase(),
      fullName: result.fullName.trim(),
      roles: {result.role.code},
      active: true,
      email: result.email,
    );
    final users = context.read<AppDependencies>().users;
    await _run(
      () async {
        await _queue(courier, 'COURIER_CREATED', {
          'username': courier.username,
          'full_name': courier.fullName,
          'password': result.password!,
          'role': result.role.code,
          if (result.email != null && result.email!.trim().isNotEmpty)
            'email': result.email!.trim(),
        });
        // O operador entra neste computador mesmo sem ligação.
        if (result.role == UserRole.operator) {
          await users.rememberOfflinePassword(courier.id, result.password!);
        }
      },
      result.role == UserRole.operator
          ? 'Conta de operador de ${result.fullName} criada. Entra na Gestão '
                'com "${result.username}".'
          : 'Conta de ${result.fullName} criada. Já pode entrar na app '
                'Entregador com "${result.username}".',
    );
  }

  Future<void> _edit(ManagedUser courier) async {
    final result = await showDialog<_CourierForm>(
      context: context,
      builder: (_) => _CourierDialog(courier: courier),
    );
    if (result == null || !mounted) return;
    await _run(
      () => _queue(
        _with(courier, fullName: result.fullName.trim()),
        'COURIER_UPDATED',
        {'full_name': result.fullName.trim()},
      ),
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
    await _run(
      () => _queue(_with(courier, active: !courier.active), 'COURIER_UPDATED', {
        'status': courier.active ? 'DISABLED' : 'ACTIVE',
      }),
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
    final users = context.read<AppDependencies>().users;
    await _run(() async {
      await _queue(courier, 'COURIER_PASSWORD_RESET', {'password': password});
      if (courier.isOperator) {
        await users.rememberOfflinePassword(courier.id, password);
      }
    }, 'Palavra-passe de ${courier.fullName} alterada.');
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
              title: 'Entregadores e operadores',
              subtitle: _couriers.isEmpty
                  ? 'Contas para entrar na app Entregador ou na Gestão'
                  : '$active ${active == 1 ? 'ativo' : 'ativos'} · '
                        '${_couriers.length} no total',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<UserRole?>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: null, label: Text('Todos')),
                      ButtonSegment(
                        value: UserRole.courier,
                        label: Text('Entregadores'),
                      ),
                      ButtonSegment(
                        value: UserRole.operator,
                        label: Text('Operadores'),
                      ),
                    ],
                    selected: {_filter},
                    onSelectionChanged: (s) =>
                        setState(() => _filter = s.first),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  FilledButton.icon(
                    onPressed: _loading ? null : _create,
                    icon: const Icon(Icons.person_add_alt_outlined, size: 18),
                    label: const Text('Nova conta'),
                  ),
                ],
              ),
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 5)
                  : _couriers.isEmpty
                  ? EmptyState(
                      icon: Icons.badge_outlined,
                      title: 'Ainda não há entregadores',
                      message:
                          'Crie uma conta para cada entregador. É com ela que '
                          'entra na app Entregador e recebe as entregas.',
                      actionLabel: 'Novo entregador',
                      onAction: _create,
                    )
                  : TableScroll(
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: const [
                          DataColumn(label: Text('NOME')),
                          DataColumn(label: Text('NOME DE ACESSO')),
                          DataColumn(label: Text('PERFIL')),
                          DataColumn(label: Text('ESTADO')),
                          DataColumn(label: Text('')),
                        ],
                        rows: [
                          for (final c in _couriers.where(_matches))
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
                                  Text(
                                    c.isOperator ? 'Operador' : 'Entregador',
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
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton(
                                        onPressed: () => _edit(c),
                                        child: const Text('Editar'),
                                      ),
                                      TextButton(
                                        onPressed: () => _resetPassword(c),
                                        child: const Text(
                                          'Mudar palavra-passe',
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => _toggleActive(c),
                                        child: Text(
                                          c.active ? 'Desativar' : 'Reativar',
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
    this.role = UserRole.courier,
  });

  final UserRole role;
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
  UserRole _role = UserRole.courier;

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
        role: _role,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        _creating ? 'Nova conta' : 'Editar ${widget.courier!.fullName}',
      ),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_creating) ...[
                SegmentedButton<UserRole>(
                  segments: const [
                    ButtonSegment(
                      value: UserRole.courier,
                      label: Text('Entregador'),
                    ),
                    ButtonSegment(
                      value: UserRole.operator,
                      label: Text('Operador'),
                    ),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: JolajuSpacing.x3),
              ],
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
                  helperText: 'Usado para entrar na app.',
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
          child: Text(_creating ? 'Criar conta' : 'Guardar alterações'),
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
