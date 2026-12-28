import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/managed_user.dart';
import '../widgets/item_details.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import 'courier_details_screen.dart';
import 'settings_screen.dart' show changeManagerPassword;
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

  ManagedUser _with(
    ManagedUser c, {
    String? fullName,
    String? username,
    bool? active,
  }) => ManagedUser(
    id: c.id,
    username: username ?? c.username,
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

  Future<void> _create(UserRole role) async {
    final result = await showDialog<_CourierForm>(
      context: context,
      builder: (_) => _CourierDialog(role: role),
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
    final store = context.read<AppDependencies>().sessionStore;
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
        await store.keepAccountPassword(courier.id, result.password!);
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
    final username = result.username.trim().toLowerCase();
    final taken = _couriers.any(
      (c) => c.id != courier.id && c.username.toLowerCase() == username,
    );
    if (taken) {
      showJolajuSnack(
        context,
        'Já existe uma conta com o nome de acesso "$username".',
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    await _run(
      () => _queue(
        _with(courier, fullName: result.fullName.trim(), username: username),
        'COURIER_UPDATED',
        {
          'full_name': result.fullName.trim(),
          if (username != courier.username) 'username': username,
        },
      ),
      'Conta de ${result.fullName} atualizada.',
    );
  }

  Future<void> _delete(ManagedUser account) async {
    final role = account.isOperator ? 'operador' : 'entregador';
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar a conta de ${account.fullName}?',
      message:
          'A conta deixa de existir e já não consegue entrar. O que o $role '
          'registou (entregas, vendas, clientes) fica no histórico. Depois '
          'pode criar outra conta de $role.',
      confirmLabel: 'Apagar conta',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deps = context.read<AppDependencies>();
    await _run(() async {
      await deps.database.db.transaction((txn) async {
        await deps.outbox.enqueue(
          txn,
          eventType: 'COURIER_DELETED',
          aggregateType: 'USER',
          aggregateId: account.id,
          payload: {'user_id': account.id},
        );
        await txn.delete('users', where: 'id = ?', whereArgs: [account.id]);
      });
      unawaited(deps.sync.syncNow());
    }, 'Conta de ${account.fullName} apagada.');
  }

  Future<void> _editManager() async {
    final auth = context.read<AuthController>();
    final name = TextEditingController(text: auth.displayName);
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar conta do gestor'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: TextField(
            controller: name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nome completo *'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(name.text.trim()),
            child: const Text('Guardar alterações'),
          ),
        ],
      ),
    );
    name.dispose();
    if (saved == null || saved.isEmpty || !mounted) return;
    final error = await auth.changeName(saved);
    if (!mounted) return;
    showJolajuSnack(
      context,
      error ?? 'Nome do gestor atualizado.',
      icon: error == null
          ? Icons.check_circle_outline_rounded
          : Icons.error_outline_rounded,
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
    final store = context.read<AppDependencies>().sessionStore;
    await _run(() async {
      await _queue(courier, 'COURIER_PASSWORD_RESET', {'password': password});
      await store.keepAccountPassword(courier.id, password);
      if (courier.isOperator) {
        await users.rememberOfflinePassword(courier.id, password);
      }
    }, 'Palavra-passe de ${courier.fullName} alterada.');
  }

  /// Mostra a palavra-passe: a guardada neste computador ou, com internet,
  /// a do servidor.
  Future<void> _showPassword(ManagedUser courier) async {
    final deps = context.read<AppDependencies>();
    final auth = context.read<AuthController>();
    String? password = await deps.sessionStore.accountPassword(courier.id);
    String? problem;
    if (password == null) {
      if (!await auth.tryGoOnline() || !deps.api.hasSession) {
        problem = 'Sem ligação. Para ver esta palavra-passe é preciso internet.';
      } else {
        try {
          password = await deps.api.revealUserPassword(courier.id);
          await deps.sessionStore.keepAccountPassword(courier.id, password);
        } on ApiException catch (e) {
          problem = e.code == 'PASSWORD_UNKNOWN' || e.status == 404
              ? 'Esta palavra-passe foi definida antes de se poder ver. '
                    'Use "Mudar palavra-passe" para definir uma nova.'
              : e.message;
        }
      }
    }
    if (!mounted) return;
    if (password == null) {
      showJolajuSnack(
        context,
        problem ?? 'Palavra-passe indisponível.',
        icon: Icons.error_outline_rounded,
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(courier.fullName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Utilizador: ${courier.username}'),
            const SizedBox(height: 8),
            SelectableText(
              'Palavra-passe: $password',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  /// Conta aberta nos detalhes (sobrevive à recriação do ecrã).
  static String? _openedId;
  static bool _managerOpen = false;

  List<ItemAction> _accountActions(ManagedUser c) => [
    ItemAction(
      label: 'Editar',
      icon: Icons.edit_outlined,
      onPressed: () => _edit(c),
    ),
    ItemAction(
      label: 'Ver palavra-passe',
      icon: Icons.visibility_outlined,
      onPressed: () => _showPassword(c),
    ),
    ItemAction(
      label: 'Mudar palavra-passe',
      icon: Icons.key_outlined,
      onPressed: () => _resetPassword(c),
    ),
    ItemAction(
      label: c.active ? 'Desativar' : 'Reativar',
      icon: c.active
          ? Icons.block_outlined
          : Icons.check_circle_outline_rounded,
      onPressed: () => _toggleActive(c),
    ),
    ItemAction(
      label: 'Apagar',
      icon: Icons.delete_outline_rounded,
      destructive: true,
      onPressed: () async {
        await _delete(c);
        if (mounted && !_couriers.any((x) => x.id == c.id)) {
          setState(() => _openedId = null);
        }
      },
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final opened = _couriers.where((c) => c.id == _openedId).firstOrNull;
    if (opened != null) {
      void back() => setState(() => _openedId = null);
      if (opened.isCourier && !opened.isOperator) {
        return CourierDetailsScreen(
          courier: opened,
          onBack: back,
          actions: [
            for (final a in _accountActions(opened)) itemActionButton(a),
          ],
        );
      }
      return ItemDetails(
        backLabel: 'Equipa',
        onBack: back,
        title: opened.fullName,
        subtitle: 'Operador · nome de acesso ${opened.username}',
        status: StatusChip(
          label: opened.active ? 'Ativo' : 'Desativado',
          tone: opened.active ? SemanticTone.success : SemanticTone.neutral,
        ),
        actions: _accountActions(opened),
        fields: [
          ('Perfil', 'Operador'),
          ('Nome de acesso', opened.username),
          ('Email', opened.email ?? ''),
        ],
      );
    }
    if (_managerOpen) {
      return ItemDetails(
        backLabel: 'Equipa',
        onBack: () => setState(() => _managerOpen = false),
        title: auth.displayName,
        subtitle: 'Gestor · nome de acesso ${auth.user?.username ?? '—'}',
        status: const StatusChip(label: 'Ativo', tone: SemanticTone.success),
        actions: [
          ItemAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: _editManager,
          ),
          ItemAction(
            label: 'Mudar palavra-passe',
            icon: Icons.key_outlined,
            onPressed: () => changeManagerPassword(context),
          ),
          // A conta do gestor não se apaga.
          const ItemAction(
            label: 'Apagar',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: null,
          ),
        ],
        fields: [
          ('Perfil', 'Gestor'),
          ('Nome de acesso', auth.user?.username ?? ''),
        ],
      );
    }
    final operators = _couriers.where((c) => c.isOperator).toList();
    final couriers = _couriers
        .where((c) => c.isCourier && !c.isOperator)
        .toList();
    final code = JolajuTypography.code(Theme.of(context).textTheme.bodyMedium);

    DataRow accountRow(String profile, ManagedUser c) => detailsRow(
      onOpen: () => setState(() => _openedId = c.id),
      cells: [
        DataCell(Text(profile)),
        DataCell(Text(c.fullName)),
        DataCell(Text(c.username, style: code)),
        DataCell(
          StatusChip(
            label: c.active ? 'Ativo' : 'Desativado',
            tone: c.active ? SemanticTone.success : SemanticTone.neutral,
            icon: c.active ? Icons.check_circle_outline : Icons.block,
          ),
        ),
      ],
    );

    DataRow emptyRow(String profile, UserRole role) => DataRow(
      cells: [
        DataCell(Text(profile)),
        const DataCell(Text('Sem conta')),
        const DataCell(Text('—')),
        DataCell(
          FilledButton.tonalIcon(
            onPressed: _loading ? null : () => _create(role),
            icon: const Icon(Icons.person_add_alt_outlined, size: 18),
            label: Text('Criar conta de ${profile.toLowerCase()}'),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SectionCard(
              title: 'Equipa',
              subtitle: 'Um gestor, um operador e um entregador',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 5)
                  : TableScroll(
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: const [
                          DataColumn(label: Text('PERFIL')),
                          DataColumn(label: Text('NOME')),
                          DataColumn(label: Text('NOME DE ACESSO')),
                          DataColumn(label: Text('ESTADO')),
                        ],
                        rows: [
                          detailsRow(
                            onOpen: () => setState(() => _managerOpen = true),
                            cells: [
                              const DataCell(Text('Gestor')),
                              DataCell(Text(auth.displayName)),
                              DataCell(
                                Text(auth.user?.username ?? '—', style: code),
                              ),
                              const DataCell(
                                StatusChip(
                                  label: 'Ativo',
                                  tone: SemanticTone.success,
                                  icon: Icons.check_circle_outline,
                                ),
                              ),
                            ],
                          ),
                          if (operators.isEmpty)
                            emptyRow('Operador', UserRole.operator)
                          else
                            for (final c in operators)
                              accountRow('Operador', c),
                          if (couriers.isEmpty)
                            emptyRow('Entregador', UserRole.courier)
                          else
                            for (final c in couriers)
                              accountRow('Entregador', c),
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
  const _CourierDialog({this.courier, this.role = UserRole.courier});

  /// Perfil da conta nova (não se escolhe no diálogo).
  final UserRole role;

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
  late final UserRole _role = widget.courier == null
      ? widget.role
      : (widget.courier!.isOperator ? UserRole.operator : UserRole.courier);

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
        _creating
            ? (_role == UserRole.operator
                  ? 'Nova conta de operador'
                  : 'Nova conta de entregador')
            : 'Editar ${widget.courier!.fullName}',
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
