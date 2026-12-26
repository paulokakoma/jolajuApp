import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/bottle.dart';
import '../widgets/pager.dart';
import '../widgets/item_details.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/kpi_card.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';

class BottlesScreen extends StatefulWidget {
  const BottlesScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<BottlesScreen> createState() => _BottlesScreenState();
}

class _BottlesScreenState extends State<BottlesScreen> {
  /// Garrafões que voltaram de clientes (controlo de danos), mais recentes
  /// primeiro.
  List<Map<String, dynamic>> _returned = const [];

  /// Todos os garrafões (cópia local), com o nome de quem os tem.
  List<Map<String, dynamic>> _all = const [];

  /// Clientes donos do garrafão (compraram o kit).
  Set<String> _owners = const {};

  bool _damaged(Map<String, dynamic> b) =>
      b['physicalState'] == 'DANIFICADO' ||
      b['condition'] == 'DANIFICADO' ||
      b['condition'] == 'INUTILIZAVEL';

  bool _sold(Map<String, dynamic> b) =>
      b['holderType'] == 'CLIENTE' && _owners.contains('${b['holderId']}');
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
    await _removeAll([b]);
    if (!mounted) return;
    _snack('Garrafão ${b['code'] ?? ''} apagado.');
  }

  /// Seleção para apagar vários de uma vez.
  bool _selecting = false;
  Set<String> _selected = {};

  /// Apaga os garrafões e volta a numerar os que ficam (GAR-000001, 2, 3...)
  /// para não ficarem buracos na numeração.
  Future<void> _removeAll(List<Map<String, dynamic>> gone) async {
    final catalog = context.read<AppDependencies>().catalog;
    for (final b in gone) {
      await catalog.deleteBottle(b);
    }
    final ids = {for (final b in gone) '${b['id']}'};
    final left = [
      for (final b in await catalog.allBottles())
        if (!ids.contains('${b['id']}')) b,
    ];
    int? number(Map<String, dynamic> b) {
      final code = '${b['code'] ?? ''}'.toUpperCase();
      return code.startsWith('GAR-') ? int.tryParse(code.substring(4)) : null;
    }

    // Por ordem crescente: o código de destino está sempre livre.
    final numbered = [
      for (final b in left)
        if (number(b) != null) b,
    ]..sort((a, b) => number(a)!.compareTo(number(b)!));
    for (var i = 0; i < numbered.length; i++) {
      final b = numbered[i];
      final code = 'GAR-${'${i + 1}'.padLeft(6, '0')}';
      if (number(b) == i + 1) continue;
      await catalog.updateBottle(
        b,
        code: code,
        condition: '${b['condition'] ?? 'BOM'}',
      );
    }
    if (!mounted) return;
    setState(() {
      _selected = {};
      _selecting = false;
    });
    widget.onDataChanged();
    await _load();
  }

  Future<void> _deleteSelected() async {
    final chosen = [
      for (final b in _all)
        if (_selected.contains('${b['id']}')) b,
    ];
    if (chosen.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar ${chosen.length} garrafões?',
      message:
          'Os garrafões saem do stock e da lista, e os que ficam voltam a ser '
          'numerados sem buracos. Os movimentos antigos ficam no histórico.',
      confirmLabel: 'Apagar ${chosen.length} garrafões',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _removeAll(chosen);
    if (mounted) _snack('${chosen.length} garrafões apagados.');
  }

  Future<void> _deleteEverything() async {
    final all = [..._all];
    if (all.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar todos os ${all.length} garrafões?',
      message:
          'Todos os garrafões saem do stock e da lista. Os movimentos antigos '
          'ficam no histórico. Não se pode desfazer.',
      confirmLabel: 'Apagar todos',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _removeAll(all);
    if (mounted) _snack('Todos os garrafões foram apagados.');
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
      final db = context.read<AppDependencies>().database.db;
      // Clientes independentes compram o kit: o garrafão passa a ser deles.
      final owners = {
        for (final r in await db.query(
          'clients',
          columns: ['id'],
          where: "customer_type IN ('ANONIMO', 'INDEPENDENTE')",
        ))
          r['id'] as String,
      };
      if (!mounted) return;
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
        _owners = owners;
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

  /// Filtro da tabela: null = todos; 'ARMAZEM', 'CLIENTE' ou 'RECOLHIDOS'.
  String? _show;
  int _page = 0;

  /// Garrafão aberto nos detalhes (sobrevive à recriação do ecrã).
  static String? _openBottle;

  Widget? _details() {
    final b = [
      ..._all,
      ..._returned,
    ].where((b) => '${b['id']}' == _openBottle).firstOrNull;
    if (b == null) return null;
    void back() => setState(() => _openBottle = null);
    final returnedAt = DateTime.tryParse('${b['lastReturnedAt'] ?? ''}');
    return ItemDetails(
      backLabel: 'Garrafões',
      onBack: back,
      title: '${b['code'] ?? '—'}',
      subtitle: _holderLabel(b),
      actions: [
        ItemAction(
          label: 'Editar',
          icon: Icons.edit_outlined,
          onPressed: () => _editBottle(b),
        ),
        ItemAction(
          label: 'Apagar',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onPressed: () async {
            await _deleteBottle(b);
            if (mounted && !_all.any((x) => x['id'] == b['id'])) back();
          },
        ),
      ],
      fields: [
        ('Onde está', _holderLabel(b)),
        ('Estado', _stateLabel(b['physicalState'])),
        ('Condição', _conditions[b['condition']] ?? '${b['condition'] ?? ''}'),
        ('Último cliente', '${b['lastClientName'] ?? ''}'),
        (
          'Recolhido em',
          returnedAt == null ? '' : Formats.dateTime(returnedAt.toLocal()),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final inStock = _all
        .where((b) => b['holderType'] == 'ARMAZEM' && !_damaged(b))
        .length;
    final sold = _all.where(_sold).length;
    final lent = _all
        .where((b) => b['holderType'] == 'CLIENTE' && !_sold(b))
        .length;
    final damaged = _all.where(_damaged).length;
    final returned = _show == 'RECOLHIDOS';
    final rows = returned
        ? _returned
        : [
            for (final b in _all)
              if (_show == null || b['holderType'] == _show) b,
          ];
    final body = theme.textTheme.bodyLarge?.copyWith(
      color: tokens.textStrong,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final muted = body?.copyWith(color: tokens.textMuted);
    final details = _loading ? null : _details();
    if (details != null) return details;

    Widget filter(String label, String? value) => Padding(
      padding: const EdgeInsets.only(right: JolajuSpacing.x2),
      child: ChoiceChip(
        label: Text(label),
        selected: _show == value,
        onSelected: (_) => setState(() {
          _show = value;
          _page = 0;
        }),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (title, value, icon, color) in [
                ('Total geral', _all.length, Icons.water_drop_outlined, null),
                (
                  'No armazém',
                  inStock,
                  Icons.warehouse_outlined,
                  tokens.aquaInk,
                ),
                ('Com clientes', lent, Icons.home_outlined, tokens.success),
                (
                  'Vendidos',
                  sold,
                  Icons.sell_outlined,
                  theme.colorScheme.primary,
                ),
                (
                  'Danificados',
                  damaged,
                  Icons.report_problem_outlined,
                  tokens.warning,
                ),
              ]) ...[
                if (title != 'Total geral')
                  const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: title,
                    value: '$value',
                    icon: icon,
                    accentColor: color,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      filter('Todos', null),
                      filter('No armazém', 'ARMAZEM'),
                      filter('Com clientes', 'CLIENTE'),
                      filter('Recolhidos', 'RECOLHIDOS'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x3),
              if (_selecting) ...[
                FilledButton.tonalIcon(
                  onPressed: _selected.isEmpty ? null : _deleteSelected,
                  style: FilledButton.styleFrom(
                    foregroundColor: JolajuColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    _selected.isEmpty
                        ? 'Apagar selecionados'
                        : 'Apagar ${_selected.length}',
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x2),
              ],
              OutlinedButton.icon(
                onPressed: returned || _all.isEmpty
                    ? null
                    : () => setState(() {
                        _selecting = !_selecting;
                        _selected = {};
                      }),
                icon: Icon(
                  _selecting ? Icons.check_rounded : Icons.checklist_rounded,
                  size: 18,
                ),
                label: Text(_selecting ? 'Concluído' : 'Selecionar'),
              ),
              const SizedBox(width: JolajuSpacing.x2),
              OutlinedButton.icon(
                onPressed: _all.isEmpty ? null : _deleteEverything,
                style: OutlinedButton.styleFrom(
                  foregroundColor: JolajuColors.danger,
                ),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Apagar todos'),
              ),
              const SizedBox(width: JolajuSpacing.x2),
              FilledButton.icon(
                onPressed: _openStockEntryDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Dar entrada de garrafões'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Expanded(
            child: _loading
                ? const TableSkeleton(columns: 4)
                : _error != null
                ? EmptyState(
                    icon: Icons.error_outline,
                    title: 'Erro ao carregar garrafões',
                    message: _error!,
                    actionLabel: 'Tentar novamente',
                    actionIcon: Icons.refresh_rounded,
                    onAction: _load,
                  )
                : SectionCard(
                    padding: EdgeInsets.zero,
                    child: rows.isEmpty
                        ? EmptyState(
                            icon: Icons.water_drop_outlined,
                            title: returned
                                ? 'Ainda sem garrafões recolhidos'
                                : 'Sem garrafões',
                            message: returned
                                ? 'Quando o entregador recolhe um garrafão, aparece aqui com o cliente de onde veio.'
                                : 'Use "Dar entrada de garrafões" para registar garrafões novos.',
                          )
                        : PagedTable(
                            total: rows.length,
                            page: _page,
                            onPage: (p) => setState(() => _page = p),
                            table: LayoutBuilder(
                              builder: (context, box) => SingleChildScrollView(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minWidth: box.maxWidth,
                                    ),
                                    child: DataTable(
                                      showCheckboxColumn:
                                          _selecting && !returned,
                                      onSelectAll: (all) => setState(() {
                                        _selected = all == true
                                            ? {
                                                for (final b in rows)
                                                  '${b['id']}',
                                              }
                                            : {};
                                      }),
                                      headingRowHeight: 52,
                                      dataRowMinHeight: 60,
                                      dataRowMaxHeight: 60,
                                      horizontalMargin: JolajuSpacing.x6,
                                      columnSpacing: JolajuSpacing.x8,
                                      dividerThickness: 0.6,
                                      headingTextStyle: theme
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            color: tokens.textMuted,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.6,
                                          ),
                                      dataTextStyle: body,
                                      columns: [
                                        const DataColumn(label: Text('CÓDIGO')),
                                        DataColumn(
                                          label: Text(
                                            returned
                                                ? 'ÚLTIMO CLIENTE'
                                                : 'ONDE ESTÁ',
                                          ),
                                        ),
                                        const DataColumn(label: Text('ESTADO')),
                                        if (returned)
                                          const DataColumn(
                                            label: Text('RECOLHIDO EM'),
                                          ),
                                      ],
                                      rows: [
                                        for (final b in pageOf(rows, _page))
                                          DataRow(
                                            selected:
                                                _selecting &&
                                                _selected.contains(
                                                  '${b['id']}',
                                                ),
                                            onSelectChanged: (_) =>
                                                setState(() {
                                                  final id = '${b['id']}';
                                                  if (!_selecting || returned) {
                                                    _openBottle = id;
                                                  } else if (!_selected.remove(
                                                    id,
                                                  )) {
                                                    _selected.add(id);
                                                  }
                                                }),
                                            cells: [
                                              DataCell(
                                                Text(
                                                  '${b['code'] ?? '—'}',
                                                  style: body?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  returned
                                                      ? '${b['lastClientName'] ?? '—'}'
                                                      : _holderLabel(b),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  b['condition'] != null &&
                                                          b['condition'] !=
                                                              'BOM'
                                                      ? '${_stateLabel(b['physicalState'])} · ${_conditions[b['condition']] ?? b['condition']}'
                                                      : _stateLabel(
                                                          b['physicalState'],
                                                        ),
                                                  style: muted,
                                                ),
                                              ),
                                              if (returned)
                                                DataCell(
                                                  Text(
                                                    Formats.dateTime(
                                                      DateTime.tryParse(
                                                        '${b['lastReturnedAt'] ?? ''}',
                                                      )?.toLocal(),
                                                    ),
                                                    style: muted,
                                                  ),
                                                ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
