import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/repositories/report_export.dart';
import '../../data/repositories/reports_repository.dart';
import 'detail_parts.dart';
import 'report_charts.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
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

  /// Cor do cartão, levada para a tela de detalhes.
  Color get color => switch (this) {
    deliveries => const Color(0xFF1E8E5A),
    financial => const Color(0xFF1565F5),
    payables => const Color(0xFFE0703A),
    clients => const Color(0xFF7C4DDB),
    bottles => const Color(0xFF0E9AA7),
  };

  String get description => switch (this) {
    deliveries => 'Feitas, falhadas e por entregador',
    financial => 'O que entrou e o que saiu',
    payables => 'Contas com vencimento no período',
    clients => 'Novos clientes e maiores clientes',
    bottles => 'Onde estão os garrafões agora',
  };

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

  /// Relatório aberto (tela de detalhes); `null` mostra os cartões.
  _Report? _opened;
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
    final period = _period;
    final future = _future;
    if (future == null) return;
    setState(() => _exporting = true);
    try {
      // Gerado neste computador com os dados locais (sem servidor).
      final report = await future;
      final title = 'Relatório · ${_report.label}';
      // Datas por extenso, em português.
      final long = DateFormat("d 'de' MMMM 'de' y", 'pt_PT');
      final generated = DateFormat(
        "d 'de' MMMM 'de' y', às' HH:mm",
        'pt_PT',
      ).format(DateTime.now());
      final range =
          '${_report.usesPeriod ? '${long.format(period.start)} a ${long.format(period.end)}' : 'Situação a ${long.format(DateTime.now())}'}'
          ' · Gerado em $generated';
      final List<int> bytes;
      if (format == 'pdf') {
        // Cabeçalho com o logótipo, a cor do relatório e os gráficos.
        final logo = (await rootBundle.load('assets/images/logo.png')).buffer
            .asUint8List();
        bytes = await ReportExport.pdf(
          report,
          title,
          range,
          logo: logo,
          accent: _report.color.toARGB32(),
          charts: [
            for (final (kind, chartTitle, points) in ReportChartData.charts(
              report,
              _report.index,
            ))
              (
                kind.name,
                chartTitle,
                [for (final p in points) (p.label, p.value)],
              ),
          ],
        );
      } else {
        bytes = ReportExport.csv(report, title, range);
      }
      final folder =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final stamp = Formats.isoDate(DateTime.now()).replaceAll('-', '');
      final file = File(
        p.join(folder.path, 'jolaju-${_report.key}-$stamp.$format'),
      );
      await file.writeAsBytes(bytes, flush: true);
      // PDF: abre logo, pronto a imprimir.
      if (format == 'pdf') await _open(file.path);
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

  void _openReport(_Report r) {
    setState(() {
      _report = r;
      _opened = r;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) =>
      _opened == null ? _cards(context) : _details(context, _opened!);

  /// Cartões coloridos, um por relatório.
  Widget _cards(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return ListView(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      children: [
        Text(
          'Relatórios',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: tokens.textStrong,
          ),
        ),
        Text(
          'Escolha um relatório para ver os detalhes e imprimir.',
          style: theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        ),
        const SizedBox(height: JolajuSpacing.x5),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 1100
                ? 3
                : box.maxWidth >= 700
                ? 2
                : 1;
            final width =
                (box.maxWidth - JolajuSpacing.x5 * (columns - 1)) / columns;
            return Wrap(
              spacing: JolajuSpacing.x5,
              runSpacing: JolajuSpacing.x5,
              children: [
                for (final r in _Report.values)
                  SizedBox(
                    width: width,
                    height: 160,
                    child: _ReportTile(report: r, onTap: () => _openReport(r)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Tela de detalhes, com a cor do cartão aberto.
  Widget _details(BuildContext context, _Report r) {
    final theme = Theme.of(context);
    final period = _period;
    final color = r.color;
    const onColor = Colors.white;

    final header = Container(
      padding: const EdgeInsets.fromLTRB(
        JolajuSpacing.x3,
        JolajuSpacing.x4,
        JolajuSpacing.x5,
        JolajuSpacing.x4,
      ),
      decoration: BoxDecoration(
        borderRadius: JolajuRadius.allLg,
        gradient: LinearGradient(
          colors: [color, Color.lerp(color, Colors.black, 0.22)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Voltar aos relatórios',
            onPressed: () => setState(() => _opened = null),
            icon: const Icon(Icons.arrow_back_rounded, color: onColor),
          ),
          const SizedBox(width: JolajuSpacing.x2),
          Icon(r.icon, color: onColor, size: 28),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.label,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: onColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  r.usesPeriod
                      ? '${Formats.date(period.start)} a ${Formats.date(period.end)}'
                      : 'Situação atual',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: onColor.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          if (r.usesPeriod) ...[
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x3),
              decoration: BoxDecoration(
                color: onColor.withValues(alpha: 0.16),
                borderRadius: JolajuRadius.allMd,
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<_Range>(
                  value: _range,
                  dropdownColor: theme.colorScheme.surface,
                  iconEnabledColor: onColor,
                  selectedItemBuilder: (context) => [
                    for (final x in _Range.values)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          x == _Range.custom ? 'Outras datas' : x.label,
                          style: const TextStyle(
                            color: onColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                  items: [
                    for (final x in _Range.values)
                      DropdownMenuItem(
                        value: x,
                        child: Text(
                          x == _Range.custom ? 'Outras datas…' : x.label,
                        ),
                      ),
                  ],
                  onChanged: (x) {
                    if (x == null) return;
                    if (x == _Range.custom) {
                      _pickCustom();
                      return;
                    }
                    setState(() => _range = x);
                    _load();
                  },
                ),
              ),
            ),
            const SizedBox(width: JolajuSpacing.x3),
          ],
          IconButton(
            tooltip: 'Exportar CSV (Excel)',
            onPressed: _exporting ? null : () => _export('csv'),
            icon: const Icon(Icons.table_view_outlined, color: onColor),
          ),
          const SizedBox(width: JolajuSpacing.x2),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: onColor,
              foregroundColor: color,
            ),
            onPressed: _exporting ? null : () => _export('pdf'),
            icon: const Icon(Icons.print_rounded, size: 18),
            label: Text(_exporting ? 'A preparar…' : 'Imprimir'),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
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
                return _ReportView(
                  key: ValueKey(r),
                  report: data,
                  color: color,
                  variant: r.index,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Cartão colorido de um relatório.
class _ReportTile extends StatefulWidget {
  const _ReportTile({required this.report, required this.onTap});
  final _Report report;
  final VoidCallback onTap;

  @override
  State<_ReportTile> createState() => _ReportTileState();
}

class _ReportTileState extends State<_ReportTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.report;
    final color = r.color;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedScale(
        scale: _hover ? 1.02 : 1,
        duration: const Duration(milliseconds: 160),
        child: Material(
          borderRadius: JolajuRadius.allLg,
          elevation: _hover ? 6 : 1,
          shadowColor: color.withValues(alpha: 0.4),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, Color.lerp(color, Colors.black, 0.25)!],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              padding: const EdgeInsets.all(JolajuSpacing.x5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: JolajuRadius.allMd,
                        ),
                        child: Icon(r.icon, color: Colors.white),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    r.label,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    r.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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

class _ReportView extends StatefulWidget {
  const _ReportView({
    super.key,
    required this.report,
    required this.color,
    required this.variant,
  });

  final LocalReport report;
  final Color color;

  /// Muda a ordem dos gráficos de relatório para relatório.
  final int variant;

  @override
  State<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<_ReportView> {
  static const _pageSize = 10;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final report = widget.report;
    final details = report.details;
    final pages = (details.rows.length / _pageSize).ceil();
    final pageRows = details.rows
        .skip(_page * _pageSize)
        .take(_pageSize)
        .toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Indicadores numa só faixa.
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: JolajuRadius.allLg,
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < report.stats.length; i++) ...[
                    if (i > 0)
                      VerticalDivider(width: 1, color: tokens.borderSubtle),
                    Expanded(child: _StatCard(stat: report.stats[i])),
                  ],
                ],
              ),
            ),
          ),
          // Gráficos coloridos e variados (pizza, montanha, palitos, cubos).
          ...() {
            final charts = ReportChartData.charts(report, widget.variant);
            if (charts.isEmpty) return const <Widget>[];
            return [
              const SizedBox(height: JolajuSpacing.x4),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = box.maxWidth >= 820 ? 2 : 1;
                  final width =
                      (box.maxWidth - JolajuSpacing.x4 * (columns - 1)) /
                      columns;
                  return Wrap(
                    spacing: JolajuSpacing.x4,
                    runSpacing: JolajuSpacing.x4,
                    children: [
                      for (final (kind, title, points) in charts)
                        SizedBox(
                          width: width,
                          child: ReportChartCard(
                            kind: kind,
                            title: title,
                            points: points,
                            color: widget.color,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ];
          }(),
          // Agrupamentos lado a lado.
          if (report.groups.isNotEmpty) ...[
            const SizedBox(height: JolajuSpacing.x4),
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 820 ? 2 : 1;
                final width =
                    (box.maxWidth - JolajuSpacing.x4 * (columns - 1)) / columns;
                return Wrap(
                  spacing: JolajuSpacing.x4,
                  runSpacing: JolajuSpacing.x4,
                  children: [
                    for (final t in report.groups)
                      SizedBox(
                        width: width,
                        child: _TableCard(table: t, maxRows: 8),
                      ),
                  ],
                );
              },
            ),
          ],
          // Lista detalhada, paginada.
          const SizedBox(height: JolajuSpacing.x4),
          _TableCard(
            table: ReportTable(
              title: details.title,
              subtitle: details.subtitle,
              columns: details.columns,
              rows: pageRows,
            ),
            total: details.rows.length,
            footer: pages <= 1
                ? null
                : Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Página ${_page + 1} de $pages',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(width: JolajuSpacing.x2),
                      IconButton(
                        tooltip: 'Anterior',
                        onPressed: _page > 0
                            ? () => setState(() => _page--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      IconButton(
                        tooltip: 'Seguinte',
                        onPressed: _page + 1 < pages
                            ? () => setState(() => _page++)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
          ),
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
    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x5),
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
  const _TableCard({
    required this.table,
    this.maxRows,
    this.total,
    this.footer,
  });

  final ReportTable table;

  /// Mostra só as primeiras linhas (agrupamentos compactos).
  final int? maxRows;

  /// Total de registos (quando [table] é só uma página).
  final int? total;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final count = '${total ?? table.rows.length} registo(s)';
    final rows = maxRows == null
        ? table.rows
        : table.rows.take(maxRows!).toList();
    return SectionCard(
      title: table.title,
      subtitle: table.subtitle == null ? count : '${table.subtitle} · $count',
      padding: EdgeInsets.zero,
      child: _withFooter(
        table.rows.isEmpty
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
                        for (final r in rows)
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
      ),
    );
  }

  Widget _withFooter(Widget body) => footer == null
      ? body
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            body,
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: JolajuSpacing.x3,
                vertical: JolajuSpacing.x1,
              ),
              child: footer,
            ),
          ],
        );
}
