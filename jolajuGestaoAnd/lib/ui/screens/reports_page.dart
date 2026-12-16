import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/report_export.dart';
import '../../data/reports.dart';
import '../widgets/common.dart';
import 'report_charts.dart';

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

  /// Cor do cartão, levada para a página de detalhes.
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
  custom('Outras datas…');

  const _Range(this.label);
  final String label;
}

/// Relatórios em cartões coloridos; cada um abre a sua página, na sua cor,
/// com gráficos e impressão em PDF. Tudo com os dados do telemóvel.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        const Text(
          'Escolha um relatório para ver os detalhes e imprimir.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 12),
        for (final r in _Report.values) ...[
          _ReportTile(
            report: r,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => _ReportDetails(report: r)),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, required this.onTap});

  final _Report report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = report.color;
    return Material(
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, Color.lerp(color, Colors.black, 0.22)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(report.icon, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        report.description,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Página de um relatório, com a cor do cartão aberto.
class _ReportDetails extends StatefulWidget {
  const _ReportDetails({required this.report});

  final _Report report;

  @override
  State<_ReportDetails> createState() => _ReportDetailsState();
}

class _ReportDetailsState extends State<_ReportDetails> {
  _Range _range = _Range.thisMonth;
  late DateTimeRange _custom = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 30)),
    end: DateTime.now(),
  );
  Future<LocalReport>? _future;
  bool _printing = false;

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

  void _load() {
    final period = _period;
    setState(() {
      _future = ReportsBuilder(context.read<AppServices>().api)
          .build(widget.report.kind, from: period.start, to: period.end);
    });
  }

  Future<void> _pickRange(_Range r) async {
    if (r == _Range.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: DateTime.now(),
        initialDateRange: _custom,
      );
      if (picked == null) return;
      _custom = picked;
    }
    _range = r;
    _load();
  }

  Future<void> _print() async {
    final future = _future;
    if (future == null) return;
    final r = widget.report;
    setState(() => _printing = true);
    try {
      final report = await future;
      final period = _period;
      final long = DateFormat("d 'de' MMMM 'de' y", 'pt_PT');
      final generated = DateFormat(
        "d 'de' MMMM 'de' y', às' HH:mm",
        'pt_PT',
      ).format(DateTime.now());
      final range =
          '${r.usesPeriod ? '${long.format(period.start)} a ${long.format(period.end)}' : 'Situação a ${long.format(DateTime.now())}'}'
          ' · Gerado em $generated';
      final logo = (await rootBundle.load('assets/branding/logo.png')).buffer
          .asUint8List();
      final bytes = await ReportExport.pdf(
        report,
        'Relatório · ${r.label}',
        range,
        logo: logo,
        accent: r.color.toARGB32(),
        charts: [
          for (final (kind, title, points) in ReportChartData.charts(
            report,
            r.index,
          ))
            (kind.name, title, [for (final p in points) (p.label, p.value)]),
        ],
      );
      final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
      // Abre a impressão do Android (imprimir, guardar em PDF ou partilhar).
      await Printing.layoutPdf(
        name: 'jolaju-${r.key}-$stamp.pdf',
        onLayout: (_) async => Uint8List.fromList(bytes),
      );
    } catch (error) {
      if (mounted) {
        notify(context, 'Não foi possível gerar o PDF: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final color = r.color;
    final period = _period;
    const onColor = Colors.white;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: color,
        foregroundColor: onColor,
        title: Text(r.label, style: const TextStyle(color: onColor)),
        actions: [
          IconButton(
            tooltip: 'Imprimir',
            onPressed: _printing ? null : _print,
            icon: _printing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: onColor,
                    ),
                  )
                : const Icon(Icons.print_rounded),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color, Color.lerp(color, Colors.black, 0.22)!],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.usesPeriod
                      ? '${Formatters.date(period.start)} a ${Formatters.date(period.end)}'
                      : 'Situação atual',
                  style: TextStyle(color: onColor.withValues(alpha: 0.9)),
                ),
                if (r.usesPeriod) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final x in _Range.values) ...[
                          // Pílula própria: o tema dos chips punha o fundo
                          // branco e o texto (branco) desaparecia.
                          Material(
                            color: _range == x
                                ? onColor
                                : onColor.withValues(alpha: 0.18),
                            shape: const StadiumBorder(),
                            child: InkWell(
                              customBorder: const StadiumBorder(),
                              onTap: () => _pickRange(x),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                child: Text(
                                  x.label,
                                  style: TextStyle(
                                    color: _range == x ? color : onColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<LocalReport>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return MessageView(
                    icon: Icons.error_outline_rounded,
                    title: 'Não foi possível gerar o relatório',
                    message: '${snapshot.error}',
                  );
                }
                final data = snapshot.data;
                if (data == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _ReportView(
                  key: ValueKey(_future),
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

class _ReportView extends StatefulWidget {
  const _ReportView({
    super.key,
    required this.report,
    required this.color,
    required this.variant,
  });

  final LocalReport report;
  final Color color;
  final int variant;

  @override
  State<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<_ReportView> {
  static const _pageSize = 10;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final details = report.details;
    final pages = (details.rows.length / _pageSize).ceil();
    final rows = details.rows.skip(_page * _pageSize).take(_pageSize);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // Indicadores em grelha de dois.
        LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final s in report.stats)
                  SizedBox(
                    width: width,
                    child: _StatCard(stat: s, color: widget.color),
                  ),
              ],
            );
          },
        ),
        for (final (kind, title, points) in ReportChartData.charts(
          report,
          widget.variant,
        )) ...[
          const SizedBox(height: 12),
          ReportChartCard(
            kind: kind,
            title: title,
            points: points,
            color: widget.color,
          ),
        ],
        for (final t in report.groups) ...[
          const SizedBox(height: 12),
          _TableCard(table: t, rows: t.rows.take(8).toList()),
        ],
        const SizedBox(height: 12),
        _TableCard(
          table: details,
          rows: rows.toList(),
          total: details.rows.length,
          footer: pages <= 1
              ? null
              : Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('Página ${_page + 1} de $pages'),
                    IconButton(
                      onPressed: _page > 0
                          ? () => setState(() => _page--)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      onPressed: _page + 1 < pages
                          ? () => setState(() => _page++)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.stat, required this.color});

  final ReportStat stat;
  final Color color;

  String _format(double v) => switch (stat.format) {
    StatFormat.money => Formatters.compactMoney(v),
    StatFormat.percent => Formatters.percent(v),
    StatFormat.integer => Formatters.integer(v.round()),
  };

  @override
  Widget build(BuildContext context) {
    final prev = stat.previous;
    String? change;
    Color? changeColor;
    if (prev != null) {
      if (stat.format == StatFormat.percent) {
        final diff = stat.value - prev;
        change =
            '${diff >= 0 ? '+' : '−'}${Formatters.percent(diff.abs())} pontos';
        changeColor = (diff >= 0) == stat.upIsGood
            ? AppTheme.success
            : AppTheme.danger;
      } else if (prev != 0) {
        final pct = (stat.value - prev) / prev.abs() * 100;
        change = '${pct >= 0 ? '+' : '−'}${Formatters.percent(pct.abs())}';
        changeColor = (pct >= 0) == stat.upIsGood
            ? AppTheme.success
            : AppTheme.danger;
      }
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stat.label,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _format(stat.value),
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (change != null)
            Text(
              '$change vs. anterior',
              style: TextStyle(color: changeColor, fontSize: 11),
            ),
        ],
      ),
    );
  }
}

/// Tabela de um relatório: cada linha com a 1.ª coluna à esquerda e as
/// restantes por baixo (cabe no telemóvel).
class _TableCard extends StatelessWidget {
  const _TableCard({
    required this.table,
    required this.rows,
    this.total,
    this.footer,
  });

  final ReportTable table;
  final List<List<String>> rows;
  final int? total;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final cols = table.columns;
    final numeric = cols.lastIndexWhere((c) => c.numeric);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              total == null ? table.title : '${table.title} ($total)',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          const Divider(height: 1),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Sem dados neste período.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.isEmpty ? '' : row[0],
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (row.length > 2 || (numeric < 0 && row.length > 1))
                            Text(
                              [
                                for (var i = 1; i < row.length; i++)
                                  if (i != numeric) row[i],
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (numeric > 0 && row.length > numeric)
                      Text(
                        row[numeric],
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
          ?footer,
        ],
      ),
    );
  }
}
