import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/bottle.dart';
import '../../data/repositories/bottle_repository.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/kpi_card.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/table_scroll.dart';
import '../widgets/status_chip.dart';

class BottlesScreen extends StatefulWidget {
  const BottlesScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<BottlesScreen> createState() => _BottlesScreenState();
}

class _BottlesScreenState extends State<BottlesScreen> {
  HolderType? _holderFilter;

  /// Garrafões que voltaram de clientes (controlo de danos), mais recentes
  /// primeiro.
  List<Map<String, dynamic>> _returned = const [];

  /// Todos os garrafões (cópia local), com o nome de quem os tem.
  List<Map<String, dynamic>> _all = const [];
  Map<String, String> _holderNames = const {};

  static const _conditions = {
    'BOM': 'Bom',
    'DANIFICADO': 'Danificado',
    'INUTILIZAVEL': 'Inutilizável',
  };

  static String _stateLabel(Object? state) => switch ('$state') {
    'VAZIO' => 'Vazio',
    'CHEIO' => 'Cheio',
    'DANIFICADO' => 'Danificado',
    'EXTRAVIADO' => 'Extraviado',
    final other => other,
  };

  String _holderLabel(Map<String, dynamic> b) {
    final type = HolderType.fromCode(b['holderType']?.toString());
    final name = _holderNames[b['holderId']?.toString() ?? ''];
    return type == HolderType.armazem || name == null
        ? type.label
        : '${type.label}: $name';
  }

  Future<Map<String, String>> _loadHolderNames() async {
    final db = context.read<AppDependencies>().database.db;
    return {
      for (final r in await db.query('clients', columns: ['id', 'name']))
        r['id'] as String: r['name'] as String,
      for (final r in await db.query('users', columns: ['id', 'full_name']))
        r['id'] as String: (r['full_name'] ?? '') as String,
    };
  }

  Future<void> _editBottle(Map<String, dynamic> b) async {
    final code = TextEditingController(text: '${b['code'] ?? ''}');
    var condition = _conditions.containsKey(b['condition'])
        ? b['condition'] as String
        : 'BOM';
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Editar garrafão ${b['code'] ?? ''}'),
          content: SizedBox(
            width: JolajuSizes.dialogSm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: code,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Código da etiqueta *',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x3),
                DropdownButtonFormField<String>(
                  initialValue: condition,
                  decoration: const InputDecoration(labelText: 'Condição'),
                  items: [
                    for (final e in _conditions.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => condition = v ?? condition,
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                if (code.text.trim().isEmpty) {
                  setDialogState(() => error = 'Indique o código.');
                  return;
                }
                try {
                  await context.read<AppDependencies>().catalog.updateBottle(
                    b,
                    code: code.text,
                    condition: condition,
                  );
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop(true);
                  }
                } on FormatException catch (e) {
                  setDialogState(() => error = e.message);
                }
              },
              child: const Text('Guardar alterações'),
            ),
          ],
        ),
      ),
    );
    code.dispose();
    if (saved != true || !mounted) return;
    _snack('Garrafão guardado.');
    widget.onDataChanged();
    await _load();
  }

  Future<void> _deleteBottle(Map<String, dynamic> b) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar o garrafão ${b['code'] ?? ''}?',
      message:
          'O garrafão sai do stock e da lista. Os movimentos antigos ficam '
          'no histórico.',
      confirmLabel: 'Apagar garrafão',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await context.read<AppDependencies>().catalog.deleteBottle(b);
    if (!mounted) return;
    _snack('Garrafão ${b['code'] ?? ''} apagado.');
    widget.onDataChanged();
    await _load();
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<List<Map<String, dynamic>>> _returnedBottles() async {
    final all = await context.read<AppDependencies>().catalog.bottlesOf(
      holderType: 'ARMAZEM',
      size: 5000,
    );
    return all
        .where((b) => (b['lastClientName'] ?? '').toString().isNotEmpty)
        .toList()
      ..sort(
        (a, b) => '${b['lastReturnedAt'] ?? ''}'.compareTo(
          '${a['lastReturnedAt'] ?? ''}',
        ),
      );
  }

  BottleTotals _totals = const BottleTotals(full: 0, empty: 0, damaged: 0);
  List<BottleBalance> _balances = const [];
  List<BottleMovement> _movements = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppDependencies>().bottles;
      final totals = await repo.totals();
      final balances = await repo.balances(holderType: _holderFilter);
      final movements = await repo.movements();
      final returned = await _returnedBottles();
      if (!mounted) return;
      final all = await context.read<AppDependencies>().catalog.allBottles();
      if (!mounted) return;
      final names = await _loadHolderNames();
      if (!mounted) return;
      setState(() {
        _returned = returned;
        _all = all;
        _holderNames = names;
        _totals = totals;
        _balances = balances;
        _movements = movements;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  /// Entrada de garrafões novos no armazém (cheios): o gestor indica a
  /// quantidade e o servidor gera os códigos GAR-, mostrados no fim para
  /// colar as etiquetas.
  Future<void> _openStockEntryDialog() async {
    final deps = context.read<AppDependencies>();
    final auth = context.read<AuthController>();
    final messenger = ScaffoldMessenger.of(context);
    final qty = TextEditingController(text: '1');
    final quantity = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Dar entrada de garrafões'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: TextField(
            controller: qty,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Quantidade',
              helperText: 'Entram cheios no armazém.',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(qty.text.trim()) ?? 0;
              if (n >= 1 && n <= 500) Navigator.of(dialogContext).pop(n);
            },
            child: const Text('Dar entrada'),
          ),
        ],
      ),
    );
    qty.dispose();
    if (quantity == null || !mounted) return;
    void fail(String message) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: JolajuColors.danger),
      );
    final List<String> codes;
    try {
      if (!await auth.tryGoOnline() || !deps.api.hasSession) {
        fail('Sem ligação à internet');
        return;
      }
      codes = await deps.api.bottleStockEntry(quantity);
    } on ApiException catch (e) {
      fail(e.isNetworkError ? 'Sem ligação à internet' : e.message);
      return;
    }
    await deps.sync.syncNow();
    widget.onDataChanged();
    await _load();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${codes.length} garrafão(ões) no armazém'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text('Cole uma etiqueta com o código em cada garrafão:'),
              const SizedBox(height: JolajuSpacing.x3),
              for (final c in codes)
                SelectableText(
                  c,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddHolderDialog([BottleBalance? editing]) async {
    final nameCtrl = TextEditingController(text: editing?.holderName ?? '');
    final fullCtrl = TextEditingController(text: '${editing?.fullCount ?? 50}');
    final emptyCtrl = TextEditingController(
      text: '${editing?.emptyCount ?? 10}',
    );
    var holderType = editing?.holderType ?? HolderType.armazem;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          // Em janelas baixas o formulário faz scroll em vez de transbordar.
          scrollable: true,
          title: Text(
            editing == null
                ? 'Registar detentor / stock inicial'
                : 'Editar ${editing.holderName}',
          ),
          content: SizedBox(
            width: JolajuSizes.dialogSm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<HolderType>(
                  initialValue: holderType,
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: [
                    for (final type in HolderType.values)
                      DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => holderType = value);
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nome do detentor *',
                    hintText: 'Ex.: Armazém Central ou João Entregador',
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: fullCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Cheios'),
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: TextField(
                        controller: emptyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Vazios'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    final name = nameCtrl.text.trim();
    final full = int.tryParse(fullCtrl.text.trim()) ?? 0;
    final empty = int.tryParse(emptyCtrl.text.trim()) ?? 0;
    nameCtrl.dispose();
    fullCtrl.dispose();
    emptyCtrl.dispose();

    if (confirmed != true || name.isEmpty || !mounted) return;
    final deps = context.read<AppDependencies>();
    if (editing != null) {
      await deps.database.db.update(
        'bottle_balances',
        {
          'holder_type': holderType.code,
          'holder_name': name,
          'full_count': full,
          'empty_count': empty,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [editing.id],
      );
      widget.onDataChanged();
      await _load();
      if (mounted) showJolajuSnack(context, 'Detentor $name guardado.');
      return;
    }
    final id = const Uuid().v4();
    await deps.database.db.insert('bottle_balances', {
      'id': id,
      'holder_type': holderType.code,
      'holder_id': id,
      'holder_name': name,
      'full_count': full,
      'empty_count': empty,
      'damaged_count': 0,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    widget.onDataChanged();
    await _load();
  }

  Future<void> _deleteHolder(BottleBalance b) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar o detentor ${b.holderName}?',
      message: 'O saldo deixa de aparecer. Os movimentos já registados ficam.',
      confirmLabel: 'Apagar detentor',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await context.read<AppDependencies>().database.db.delete(
      'bottle_balances',
      where: 'id = ?',
      whereArgs: [b.id],
    );
    widget.onDataChanged();
    await _load();
    if (mounted) showJolajuSnack(context, 'Detentor ${b.holderName} apagado.');
  }

  Future<void> _openMovementDialog() async {
    final allBalances = await context
        .read<AppDependencies>()
        .bottles
        .balances();
    if (!mounted) return;
    if (allBalances.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'São necessários pelo menos dois detentores (ex.: Armazém e Entregador) para registar um movimento.',
          ),
        ),
      );
      return;
    }

    var from = allBalances.first;
    var to = allBalances[1];
    var state = BottleState.cheio;
    final qtyCtrl = TextEditingController(text: '1');
    final codeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? dialogError;

    final moved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          // Em janelas baixas o formulário faz scroll em vez de transbordar.
          scrollable: true,
          title: const Text('Movimentar garrafões'),
          content: SizedBox(
            width: JolajuSizes.dialogMd,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dialogError != null) ...[
                  Text(
                    dialogError!,
                    style: TextStyle(color: JolajuTokens.of(context).danger),
                  ),
                  const SizedBox(height: JolajuSpacing.x3),
                ],
                DropdownButtonFormField<BottleBalance>(
                  initialValue: from,
                  decoration: const InputDecoration(labelText: 'Origem'),
                  items: [
                    for (final b in allBalances)
                      DropdownMenuItem(
                        value: b,
                        child: Text(
                          '${b.holderName} (${b.holderType.label} · ${b.fullCount}C / ${b.emptyCount}V)',
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => from = value);
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                DropdownButtonFormField<BottleBalance>(
                  initialValue: to,
                  decoration: const InputDecoration(labelText: 'Destino'),
                  items: [
                    for (final b in allBalances)
                      DropdownMenuItem(
                        value: b,
                        child: Text('${b.holderName} (${b.holderType.label})'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => to = value);
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<BottleState>(
                        initialValue: state,
                        decoration: const InputDecoration(
                          labelText: 'Estado físico',
                        ),
                        items: [
                          for (final s in BottleState.values)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                        ],
                        onChanged: (value) {
                          if (value != null)
                            setDialogState(() => state = value);
                        },
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quantidade',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Código do garrafão (opcional)',
                    hintText: 'Ex.: GAR-000012',
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Motivo / notas',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                try {
                  await context
                      .read<AppDependencies>()
                      .bottles
                      .registerMovement(
                        from: from,
                        to: to,
                        state: state,
                        quantity: qty,
                        bottleCode: codeCtrl.text.trim().isEmpty
                            ? null
                            : codeCtrl.text.trim(),
                        notes: notesCtrl.text.trim().isEmpty
                            ? null
                            : notesCtrl.text.trim(),
                      );
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop(true);
                  }
                } on AppException catch (exception) {
                  setDialogState(() => dialogError = exception.message);
                }
              },
              child: const Text('Registar movimento'),
            ),
          ],
        ),
      ),
    );

    qtyCtrl.dispose();
    codeCtrl.dispose();
    notesCtrl.dispose();

    if (moved == true && mounted) {
      widget.onDataChanged();
      await context.read<AppDependencies>().sync.refreshCounts();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Movimento de garrafões registado localmente.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return DefaultTabController(
      length: 4,
      child: Padding(
        padding: const EdgeInsets.all(JolajuSpacing.x8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // KPIs
            Row(
              children: [
                Expanded(
                  child: KpiCard(
                    title: 'Total de garrafões',
                    value: '${_totals.total}',
                    icon: Icons.water_drop_outlined,
                    subtitle: 'Soma de todos os detentores locais',
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Cheios',
                    value: '${_totals.full}',
                    icon: Icons.check_circle_outline,
                    accentColor: tokens.success,
                    containerColor: tokens.successContainer,
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Vazios',
                    value: '${_totals.empty}',
                    icon: Icons.opacity_outlined,
                    accentColor: tokens.aquaInk,
                    containerColor: tokens.aquaContainer,
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Danificados',
                    value: '${_totals.damaged}',
                    icon: Icons.report_problem_outlined,
                    accentColor: tokens.warning,
                    containerColor: tokens.warningContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: JolajuSpacing.x5),

            // Tabs + ações
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: const SizedBox(
                      width: 460,
                      child: TabBar(
                        tabs: [
                          Tab(text: 'Garrafões'),
                          Tab(text: 'Saldos por detentor'),
                          Tab(text: 'Histórico de movimentos'),
                          Tab(text: 'Recolhidos'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x3),
                OutlinedButton.icon(
                  onPressed: _openAddHolderDialog,
                  icon: const Icon(Icons.warehouse_outlined, size: 18),
                  label: const Text('Registar detentor'),
                ),
                const SizedBox(width: JolajuSpacing.x3),
                FilledButton.icon(
                  onPressed: _openStockEntryDialog,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Dar entrada de garrafões'),
                ),
                const SizedBox(width: JolajuSpacing.x3),
                FilledButton.icon(
                  onPressed: _openMovementDialog,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Movimentar garrafões'),
                ),
              ],
            ),
            const SizedBox(height: JolajuSpacing.x4),

            Expanded(
              child: _loading
                  ? const TableSkeleton(columns: 5)
                  : _error != null
                  ? EmptyState(
                      icon: Icons.error_outline,
                      title: 'Erro ao carregar garrafões',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _load,
                    )
                  : TabBarView(
                      children: [
                        // Todos os garrafões, com Editar e Apagar
                        SectionCard(
                          title: 'Todos os garrafões',
                          subtitle: '${_all.length} garrafão(ões) com etiqueta',
                          padding: EdgeInsets.zero,
                          child: _all.isEmpty
                              ? const EmptyState(
                                  icon: Icons.water_drop_outlined,
                                  title: 'Ainda sem garrafões',
                                  message: 'Use "Dar entrada de garrafões" para registar garrafões novos.',
                                )
                              : TableScroll(
                                  child: DataTable(
                                    columns: const [
                                      DataColumn(label: Text('CÓDIGO')),
                                      DataColumn(label: Text('ESTADO')),
                                      DataColumn(label: Text('ONDE ESTÁ')),
                                      DataColumn(label: Text('CONDIÇÃO')),
                                      DataColumn(label: Text('')),
                                    ],
                                    rows: [
                                      for (final b in _all)
                                        DataRow(
                                          cells: [
                                            DataCell(
                                              Text('${b['code'] ?? '—'}'),
                                            ),
                                            DataCell(
                                              Text(
                                                _stateLabel(b['physicalState']),
                                              ),
                                            ),
                                            DataCell(Text(_holderLabel(b))),
                                            DataCell(
                                              Text(
                                                _conditions[b['condition']] ??
                                                    '${b['condition'] ?? '—'}',
                                              ),
                                            ),
                                            DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        _editBottle(b),
                                                    child: const Text('Editar'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        _deleteBottle(b),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor:
                                                          JolajuColors.danger,
                                                    ),
                                                    child: const Text('Apagar'),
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

                        // Tab 1: Saldos
                        SectionCard(
                          title: 'Posse derivada por detentor',
                          trailing: Wrap(
                            spacing: JolajuSpacing.x2,
                            children: [
                              ChoiceChip(
                                label: const Text('Todos'),
                                selected: _holderFilter == null,
                                onSelected: (_) {
                                  setState(() => _holderFilter = null);
                                  _load();
                                },
                              ),
                              for (final type in HolderType.values)
                                ChoiceChip(
                                  label: Text(type.label),
                                  selected: _holderFilter == type,
                                  onSelected: (_) {
                                    setState(() => _holderFilter = type);
                                    _load();
                                  },
                                ),
                            ],
                          ),
                          padding: EdgeInsets.zero,
                          child: _balances.isEmpty
                              ? EmptyState(
                                  icon: Icons.water_drop_outlined,
                                  title: 'Sem saldos de garrafões locais',
                                  message: 'Registe um detentor (ex.: Armazém Central) ou sincronize com o servidor.',
                                  actionLabel: 'Registar detentor',
                                  onAction: _openAddHolderDialog,
                                )
                              : TableScroll(
                                  child: DataTable(
                                    columns: const [
                                      DataColumn(label: Text('DETENTOR')),
                                      DataColumn(label: Text('TIPO')),
                                      DataColumn(
                                        numeric: true,
                                        label: Text('CHEIOS'),
                                      ),
                                      DataColumn(
                                        numeric: true,
                                        label: Text('VAZIOS'),
                                      ),
                                      DataColumn(
                                        numeric: true,
                                        label: Text('DANIFICADOS'),
                                      ),
                                      DataColumn(
                                        numeric: true,
                                        label: Text('TOTAL'),
                                      ),
                                      DataColumn(label: Text('ATUALIZADO')),
                                      DataColumn(label: Text('AÇÕES')),
                                    ],
                                    rows: [
                                      for (final b in _balances)
                                        DataRow(
                                          cells: [
                                            DataCell(
                                              Text(
                                                b.holderName,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      color: tokens.textStrong,
                                                    ),
                                              ),
                                            ),
                                            DataCell(Text(b.holderType.label)),
                                            DataCell(Text('${b.fullCount}')),
                                            DataCell(Text('${b.emptyCount}')),
                                            DataCell(Text('${b.damagedCount}')),
                                            DataCell(
                                              Text(
                                                '${b.total}',
                                                style:
                                                    theme.textTheme.titleSmall,
                                              ),
                                            ),
                                            DataCell(
                                              Text(
                                                Formats.dateTime(b.updatedAt),
                                              ),
                                            ),
                                            DataCell(
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        _openAddHolderDialog(b),
                                                    child: const Text('Editar'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        _deleteHolder(b),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor:
                                                          JolajuColors.danger,
                                                    ),
                                                    child: const Text('Apagar'),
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

                        // Tab 2: Movimentos imutáveis
                        SectionCard(
                          title: 'Movimentos imutáveis',
                          subtitle:
                              '${_movements.length} registo(s) de movimentação',
                          padding: EdgeInsets.zero,
                          child: _movements.isEmpty
                              ? const EmptyState(
                                  icon: Icons.history,
                                  title: 'Ainda não há movimentos',
                                  message: 'Os movimentos entre armazém, entregadores e clientes ficam registados aqui de forma imutável.',
                                )
                              : TableScroll(
                                  child: DataTable(
                                    columns: const [
                                      DataColumn(label: Text('DATA/HORA')),
                                      DataColumn(label: Text('ESTADO')),
                                      DataColumn(
                                        numeric: true,
                                        label: Text('QTD'),
                                      ),
                                      DataColumn(label: Text('ORIGEM')),
                                      DataColumn(label: Text('DESTINO')),
                                      DataColumn(label: Text('CÓDIGO')),
                                      DataColumn(label: Text('SINCRONIZAÇÃO')),
                                    ],
                                    rows: [
                                      for (final m in _movements)
                                        DataRow(
                                          cells: [
                                            DataCell(
                                              Text(
                                                Formats.dateTime(m.occurredAt),
                                              ),
                                            ),
                                            DataCell(Text(m.state.label)),
                                            DataCell(Text('${m.quantity}')),
                                            DataCell(
                                              Text(
                                                '${m.fromHolderName} (${m.fromHolderType.label})',
                                              ),
                                            ),
                                            DataCell(
                                              Text(
                                                '${m.toHolderName} (${m.toHolderType.label})',
                                              ),
                                            ),
                                            DataCell(Text(m.bottleCode ?? '—')),
                                            DataCell(
                                              SyncStatusChip(
                                                syncStatus: m.syncStatus,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                        ),

                        // Tab 3: Recolhidos, com o último cliente
                        SectionCard(
                          title: 'Garrafões recolhidos',
                          subtitle: 'No armazém, com o último cliente que os teve (controlo de danos)',
                          padding: EdgeInsets.zero,
                          child: _returned.isEmpty
                              ? const EmptyState(
                                  icon: Icons.assignment_return_outlined,
                                  title: 'Ainda sem garrafões recolhidos',
                                  message: 'Quando o entregador recolhe um garrafão, aparece aqui com o cliente de onde veio.',
                                )
                              : TableScroll(
                                  child: DataTable(
                                    columns: const [
                                      DataColumn(label: Text('CÓDIGO')),
                                      DataColumn(label: Text('ESTADO')),
                                      DataColumn(label: Text('ÚLTIMO CLIENTE')),
                                      DataColumn(label: Text('RECOLHIDO EM')),
                                    ],
                                    rows: [
                                      for (final b in _returned)
                                        DataRow(
                                          cells: [
                                            DataCell(
                                              Text('${b['code'] ?? '—'}'),
                                            ),
                                            DataCell(
                                              Text(
                                                switch ('${b['physicalState']}') {
                                                  'VAZIO' => 'Vazio',
                                                  'CHEIO' => 'Cheio',
                                                  'DANIFICADO' => 'Danificado',
                                                  final other => other,
                                                },
                                              ),
                                            ),
                                            DataCell(
                                              Text('${b['lastClientName']}'),
                                            ),
                                            DataCell(
                                              Text(
                                                Formats.dateTime(
                                                  DateTime.tryParse(
                                                    '${b['lastReturnedAt'] ?? ''}',
                                                  )?.toLocal(),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
