import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/sync_actions.dart';
import '../widgets/table_scroll.dart';

enum _Report {
  deliveries('deliveries', 'Entregas', Icons.local_shipping_outlined, true),
  financial('financial', 'Financeiro', Icons.account_balance_wallet_outlined, true),
  payables('payables', 'Contas a pagar', Icons.event_note_outlined, true),
  clients('clients', 'Clientes', Icons.groups_outlined, false),
  bottles('bottles', 'Garrafões', Icons.water_drop_outlined, false);

  const _Report(this.key, this.label, this.icon, this.usesPeriod);
  final String key;
  final String label;
  final IconData icon;
  final bool usesPeriod;
}

enum _Range {
  thisMonth('Este mês'),
  lastMonth('Mês passado'),
  last30('Últimos 30 dias'),
  thisYear('Este ano'),
  custom('Personalizado');

  const _Range(this.label);
  final String label;
}

/// Relatórios calculados no servidor, com pré-visualização e exportação
/// CSV/PDF para a pasta Transferências. Cada exportação fica auditada.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _Report _report = _Report.deliveries;
  _Range _range = _Range.thisMonth;
  late DateTimeRange _custom = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 30)),
    end: DateTime.now(),
  );
  Future<Map<String, dynamic>>? _future;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTimeRange get _period {
    final now = DateTime.now();
    return switch (_range) {
      _Range.thisMonth => DateTimeRange(start: DateTime(now.year, now.month), end: now),
      _Range.lastMonth => DateTimeRange(
          start: DateTime(now.year, now.month - 1),
          end: DateTime(now.year, now.month, 0),
        ),
      _Range.last30 => DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
      _Range.thisYear => DateTimeRange(start: DateTime(now.year), end: now),
      _Range.custom => _custom,
    };
  }

  void _load() {
    final api = context.read<AppDependencies>().api;
    if (!api.hasSession) {
      setState(() => _future = null);
      return;
    }
    final period = _period;
    setState(() {
      _future = api.report(_report.key, from: period.start, to: period.end);
    });
  }

  Future<void> _pickCustom() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: _custom,
    );
    if (picked == null) return;
    setState(() {
      _custom = picked;
      _range = _Range.custom;
    });
    _load();
  }

  Future<void> _export(String format) async {
    final api = context.read<AppDependencies>().api;
    final period = _period;
    setState(() => _exporting = true);
    try {
      final bytes = await api.exportReport(_report.key, format, from: period.start, to: period.end);
      final folder = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      final stamp = Formats.isoDate(DateTime.now()).replaceAll('-', '');
      final file = File(p.join(folder.path, 'jolaju-${_report.key}-$stamp.$format'));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exportado para ${file.path}'),
          action: SnackBarAction(label: 'Abrir', onPressed: () => _open(file.path)),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } on FileSystemException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível gravar o ficheiro: ${error.message}')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  static Future<void> _open(String path) async {
    if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isWindows) {
      await Process.run('explorer', [path]);
    } else {
      await Process.run('xdg-open', [path]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final api = context.read<AppDependencies>().api;
    final period = _period;

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: JolajuSpacing.x2,
            runSpacing: JolajuSpacing.x2,
            children: [
              for (final r in _Report.values)
                ChoiceChip(
                  avatar: Icon(r.icon, size: 18),
                  label: Text(r.label),
                  selected: r == _report,
                  onSelected: (_) {
                    setState(() => _report = r);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x3),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: JolajuSpacing.x3,
            runSpacing: JolajuSpacing.x3,
            children: [
              if (_report.usesPeriod)
                Wrap(
                  spacing: JolajuSpacing.x2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final r in _Range.values.where((r) => r != _Range.custom))
                      ChoiceChip(
                        label: Text(r.label),
                        selected: r == _range,
                        onSelected: (_) {
                          setState(() => _range = r);
                          _load();
                        },
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.date_range_outlined, size: 18),
                      label: Text(
                        _range == _Range.custom
                            ? '${Formats.date(period.start)} – ${Formats.date(period.end)}'
                            : 'Outras datas',
                      ),
                      onPressed: _pickCustom,
                    ),
                  ],
                )
              else
                Text(
                  _report == _Report.bottles ? 'Posse atual' : 'Todos os registos',
                  style: theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
                ),
              Wrap(
                spacing: JolajuSpacing.x2,
                children: [
                  OutlinedButton.icon(
                    onPressed: _exporting || !api.hasSession ? null : () => _export('csv'),
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text('Exportar CSV'),
                  ),
                  FilledButton.icon(
                    onPressed: _exporting || !api.hasSession ? null : () => _export('pdf'),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(_exporting ? 'A exportar…' : 'Exportar PDF'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Expanded(
            child: _future == null
                ? EmptyState(
                    icon: Icons.lock_outline,
                    title: 'Inicie sessão para ver relatórios',
                    message: 'Os relatórios são calculados no servidor com todos os dados da empresa.',
                    actionLabel: 'Iniciar sessão',
                    onAction: () async {
                      if (await showLoginForSync(context)) _load();
                    },
                  )
                : FutureBuilder<Map<String, dynamic>>(
                    future: _future,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        return EmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Não foi possível gerar o relatório',
                          message: error is ApiException ? error.message : '$error',
                          actionLabel: 'Tentar novamente',
                          onAction: _load,
                        );
                      }
                      final data = snapshot.data;
                      if (data == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return _ReportView(data: data);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final columns = [for (final c in (data['columns'] as List? ?? const [])) c.toString()];
    final rows = [
      for (final r in (data['rows'] as List? ?? const []))
        if (r is List) [for (final v in r) v.toString()],
    ];
    final totals = Map<String, dynamic>.from(data['totals'] as Map? ?? const {});

    return SectionCard(
      title: data['title']?.toString(),
      subtitle: '${data['subtitle'] ?? ''} · ${rows.length} registo(s)',
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (totals.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(JolajuSpacing.x4),
              child: Wrap(
                spacing: JolajuSpacing.x8,
                runSpacing: JolajuSpacing.x3,
                children: [
                  for (final t in totals.entries)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.key, style: theme.textTheme.labelSmall?.copyWith(color: tokens.textMuted)),
                        Text(
                          '${t.value}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: tokens.textStrong,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          Divider(height: 1, color: tokens.borderSubtle),
          Expanded(
            child: rows.isEmpty
                ? const EmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Sem registos',
                    message: 'Não há dados para os filtros escolhidos.',
                  )
                : TableScroll(
                    child: DataTable(
                      columns: [for (final c in columns) DataColumn(label: Text(c.toUpperCase()))],
                      rows: [
                        for (final r in rows.take(500))
                          DataRow(cells: [for (final v in r) DataCell(Text(v))]),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
