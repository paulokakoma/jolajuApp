import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/repositories/reports_repository.dart';
import 'detail_parts.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/sync_actions.dart';
import '../widgets/skeleton.dart';

enum _Report {
  deliveries('deliveries', 'Entregas', Icons.local_shipping_outlined, true),
  financial(
    'financial',
    'Financeiro',
    Icons.account_balance_wallet_outlined,
    true,
  ),
  payables('payables', 'Contas a pagar', Icons.event_note_outlined, true),
  clients('clients', 'Clientes', Icons.groups_outlined, true),
  bottles('bottles', 'Garrafões', Icons.water_drop_outlined, false);

  const _Report(this.key, this.label, this.icon, this.usesPeriod);
  final String key;
  final String label;
  final IconData icon;
  final bool usesPeriod;

  ReportKind get kind => switch (this) {
    deliveries => ReportKind.deliveries,
    financial => ReportKind.financial,
    payables => ReportKind.payables,
    clients => ReportKind.clients,
    bottles => ReportKind.bottles,
  };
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

/// Relatórios calculados na base local (funcionam sem servidor): resumo com
/// comparação ao período anterior, agrupamentos e a lista de registos. A
/// exportação CSV/PDF é feita pelo servidor, quando há ligação.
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
  Future<LocalReport>? _future;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTimeRange get _period {
    final now = DateTime.now();
    return switch (_range) {
      _Range.thisMonth => DateTimeRange(
        start: DateTime(now.year, now.month),
        end: now,
      ),
      _Range.lastMonth => DateTimeRange(
        start: DateTime(now.year, now.month - 1),
        end: DateTime(now.year, now.month, 0),
      ),
      _Range.last30 => DateTimeRange(
        start: now.subtract(const Duration(days: 30)),
        end: now,
      ),
      _Range.thisYear => DateTimeRange(start: DateTime(now.year), end: now),
      _Range.custom => _custom,
    };
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    final period = _period;
    setState(() {
      _future = context.read<AppDependencies>().reports.build(
        _report.kind,
        from: period.start,
        to: period.end,
      );
    });
    // A exportação usa o servidor: entra sozinho em segundo plano.
    final online = await ensureOnline(context);
    if (mounted && online) setState(() {});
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
      final bytes = await api.exportReport(
        _report.key,
        format,
        from: period.start,
        to: period.end,
      );
      final folder =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final stamp = Formats.isoDate(DateTime.now()).replaceAll('-', '');
      final file = File(
        p.join(folder.path, 'jolaju-${_report.key}-$stamp.$format'),
      );
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exportado para ${file.path}'),
          action: SnackBarAction(
            label: 'Abrir',
            onPressed: () => _open(file.path),
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } on FileSystemException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível gravar o ficheiro: ${error.message}'),
        ),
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
                    for (final r in _Range.values.where(
                      (r) => r != _Range.custom,
                    ))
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
                  _report == _Report.bottles
                      ? 'Posse atual'
                      : 'Todos os registos',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              Wrap(
                spacing: JolajuSpacing.x2,
                children: [
                  OutlinedButton.icon(
                    onPressed: _exporting || !api.hasSession
                        ? null
                        : () => _export('csv'),
                    icon: const Icon(Icons.table_view_outlined, size: 18),
                    label: const Text('Exportar CSV'),
                  ),
                  FilledButton.icon(
                    onPressed: _exporting || !api.hasSession
                        ? null
                        : () => _export('pdf'),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: Text(_exporting ? 'A exportar…' : 'Exportar PDF'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Expanded(
            child: FutureBuilder<LocalReport>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'Não foi possível gerar o relatório',
                    message: '${snapshot.error}',
                    actionLabel: 'Tentar novamente',
                    actionIcon: Icons.refresh_rounded,
                    onAction: _load,
                  );
                }
                final data = snapshot.data;
                if (data == null) return const _ReportSkeleton();
                return _ReportView(report: data);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportSkeleton extends StatelessWidget {
  const _ReportSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        KpiRowSkeleton(),
        SizedBox(height: JolajuSpacing.x5),
        Expanded(child: TableSkeleton(rows: 8, columns: 6)),
      ],
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report});

  final LocalReport report;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailStats(
            children: [for (final s in report.stats) _StatCard(stat: s)],
          ),
          for (final table in report.groups) ...[
            const SizedBox(height: JolajuSpacing.x5),
            _TableCard(table: table),
          ],
          const SizedBox(height: JolajuSpacing.x5),
          _TableCard(table: report.details),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.stat});

  final ReportStat stat;

  String _format(double v) => switch (stat.format) {
    StatFormat.money => Formats.compactMoney(v),
    StatFormat.percent => Formats.percent(v),
    StatFormat.integer => Formats.integer(v.round()),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final prev = stat.previous;
    String? change;
    Color? color;
    if (prev != null) {
      if (stat.format == StatFormat.percent) {
        final diff = stat.value - prev;
        change =
            '${diff >= 0 ? '+' : '−'}${Formats.percent(diff.abs())} pontos';
        color = (diff >= 0) == stat.upIsGood ? tokens.success : tokens.danger;
      } else if (prev != 0) {
        final pct = (stat.value - prev) / prev.abs() * 100;
        change = '${pct >= 0 ? '+' : '−'}${Formats.percent(pct.abs())}';
        color = (pct >= 0) == stat.upIsGood ? tokens.success : tokens.danger;
      }
    }
    final detail = [
      if (change != null) '$change vs. período anterior',
      if (stat.note != null) stat.note!,
    ].join(' · ');
    return _ColoredDetail(
      label: stat.label,
      value: _format(stat.value),
      detail: detail.isEmpty ? null : detail,
      changeColor: color,
      change: change,
    );
  }
}

/// [DetailStat] com a variação colorida (verde se melhora, vermelho se piora).
class _ColoredDetail extends StatelessWidget {
  const _ColoredDetail({
    required this.label,
    required this.value,
    required this.detail,
    required this.change,
    required this.changeColor,
  });

  final String label;
  final String value;
  final String? detail;
  final String? change;
  final Color? changeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final rest = detail == null || change == null
        ? detail
        : detail!.substring(change!.length);
    return Container(
      padding: const EdgeInsets.all(JolajuSpacing.x5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x2),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: tokens.textStrong,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: JolajuSpacing.x1),
            Text.rich(
              TextSpan(
                children: [
                  if (change != null)
                    TextSpan(
                      text: change,
                      style: TextStyle(
                        color: changeColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (rest != null) TextSpan(text: rest),
                ],
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard({required this.table});

  final ReportTable table;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final count = '${table.rows.length} registo(s)';
    return SectionCard(
      title: table.title,
      subtitle: table.subtitle == null ? count : '${table.subtitle} · $count',
      padding: EdgeInsets.zero,
      child: table.rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(JolajuSpacing.x5),
              child: Text(
                'Sem registos neste período.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: tokens.textMuted),
              ),
            )
          : LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: box.maxWidth),
                  child: DataTable(
                    columns: [
                      for (final c in table.columns)
                        DataColumn(
                          numeric: c.numeric,
                          label: Text(c.label.toUpperCase()),
                        ),
                    ],
                    rows: [
                      for (final r in table.rows)
                        DataRow(
                          cells: [
                            for (var i = 0; i < r.length; i++)
                              DataCell(
                                Text(
                                  r[i],
                                  style: table.columns[i].numeric
                                      ? const TextStyle(
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        )
                                      : null,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
