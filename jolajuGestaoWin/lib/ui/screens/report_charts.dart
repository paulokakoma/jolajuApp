import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/repositories/reports_repository.dart';

/// Um ponto de um gráfico (rótulo + valor).
class ChartPoint {
  const ChartPoint(this.label, this.value);
  final String label;
  final double value;
}

/// Tipos de gráfico dos relatórios (vão variando de relatório para relatório).
enum ReportChartKind { pie, area, sticks, cubes }

/// Extrai dos relatórios os dados para os gráficos.
abstract final class ReportChartData {
  /// Lê números formatados ("1 234,50 AOA", "12", "45%").
  static double parse(String text) {
    var t = text.replaceAll(RegExp(r'[^0-9,.\-]'), '');
    if (t.isEmpty) return 0;
    if (t.contains(',')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'\.\d{3}($|\.)').hasMatch(t)) {
      t = t.replaceAll('.', '');
    }
    return double.tryParse(t) ?? 0;
  }

  /// Agrupamento → fatias/barras: rótulo na 1.ª coluna, valor na 1.ª
  /// coluna numérica. Junta o resto em "Outros" a partir de [max].
  static List<ChartPoint> group(ReportTable t, {int max = 6}) {
    final col = t.columns.indexWhere((c) => c.numeric);
    if (col < 0) return const [];
    final points = [
      for (final r in t.rows)
        if (r.length > col)
          ChartPoint(r[0].isEmpty ? '—' : r[0], parse(r[col])),
    ]..removeWhere((p) => p.value <= 0);
    points.sort((a, b) => b.value.compareTo(a.value));
    if (points.length <= max) return points;
    final rest = points.skip(max - 1).fold<double>(0, (s, p) => s + p.value);
    return [...points.take(max - 1), ChartPoint('Outros', rest)];
  }

  /// Lista detalhada → evolução por dia (soma do valor em AOA, se houver;
  /// senão, número de registos).
  static List<ChartPoint> daily(ReportTable t) {
    if (t.columns.isEmpty) return const [];
    final money = t.columns.lastIndexWhere(
      (c) => c.numeric && c.label.contains('AOA'),
    );
    final byDay = <DateTime, double>{};
    for (final r in t.rows) {
      final m = RegExp(r'(\d{2})/(\d{2})/(\d{4})').firstMatch(r[0]);
      if (m == null) continue;
      final day = DateTime(
        int.parse(m[3]!),
        int.parse(m[2]!),
        int.parse(m[1]!),
      );
      final v = money >= 0 && r.length > money ? parse(r[money]) : 1.0;
      byDay[day] = (byDay[day] ?? 0) + v;
    }
    final days = byDay.keys.toList()..sort();
    return [
      for (final d in days)
        ChartPoint(
          '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}',
          byDay[d]!,
        ),
    ];
  }

  /// Gráficos de um relatório, por ordem que varia com o relatório.
  static List<(ReportChartKind, String, List<ChartPoint>)> charts(
    LocalReport report,
    int variant,
  ) {
    final out = <(ReportChartKind, String, List<ChartPoint>)>[];
    final g = report.groups;
    final pie = g.isNotEmpty ? group(g[0]) : const <ChartPoint>[];
    final sticks = g.length > 1 ? group(g[1], max: 10) : const <ChartPoint>[];
    final area = daily(report.details);
    final cubes = [
      for (final s in report.stats.take(4)) ChartPoint(s.label, s.value),
    ];
    final candidates = <(ReportChartKind, String, List<ChartPoint>)>[
      if (pie.isNotEmpty) (ReportChartKind.pie, g[0].title, pie),
      if (area.length > 1) (ReportChartKind.area, 'Evolução no período', area),
      if (sticks.isNotEmpty) (ReportChartKind.sticks, g[1].title, sticks),
      if (cubes.any((c) => c.value > 0))
        (ReportChartKind.cubes, 'Resumo', cubes),
    ];
    if (candidates.isEmpty) return out;
    final start = variant % candidates.length;
    for (var i = 0; i < candidates.length; i++) {
      out.add(candidates[(start + i) % candidates.length]);
    }
    return out;
  }
}

/// Paleta a partir da cor do relatório, com tons distintos para categorias.
List<Color> reportPalette(Color base) {
  final hsl = HSLColor.fromColor(base);
  return [
    for (var i = 0; i < 10; i++)
      hsl
          .withHue((hsl.hue + i * 36) % 360)
          .withLightness((0.42 + (i % 3) * 0.08).clamp(0.3, 0.7))
          .withSaturation(math.max(0.55, hsl.saturation))
          .toColor(),
  ];
}

/// Cartão com um gráfico.
class ReportChartCard extends StatelessWidget {
  const ReportChartCard({
    super.key,
    required this.kind,
    required this.title,
    required this.points,
    required this.color,
  });

  final ReportChartKind kind;
  final String title;
  final List<ChartPoint> points;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final palette = reportPalette(color);
    final chart = switch (kind) {
      ReportChartKind.pie => _Pie(points: points, palette: palette),
      ReportChartKind.area => _Area(points: points, color: color),
      ReportChartKind.sticks => _Sticks(points: points, palette: palette),
      ReportChartKind.cubes => _Cubes(points: points, palette: palette),
    };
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
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: JolajuSpacing.x2),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          SizedBox(height: 220, child: chart),
        ],
      ),
    );
  }
}

String _short(double v) => v >= 1000
    ? Formats.compactMoney(v).replaceAll(' AOA', '')
    : (v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1));

class _Pie extends StatelessWidget {
  const _Pie({required this.points, required this.palette});
  final List<ChartPoint> points;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final total = points.fold<double>(0, (s, p) => s + p.value);
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 42,
              sections: [
                for (var i = 0; i < points.length; i++)
                  PieChartSectionData(
                    value: points[i].value,
                    color: palette[i % palette.length],
                    radius: 54,
                    title: total == 0
                        ? ''
                        : '${(points[i].value / total * 100).round()}%',
                    titleStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: JolajuSpacing.x3),
        SizedBox(
          width: 150,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < points.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: palette[i % palette.length],
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          points[i].label,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Area extends StatelessWidget {
  const _Area({required this.points, required this.color});
  final List<ChartPoint> points;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final maxY = points.fold<double>(0, (m, p) => math.max(m, p.value));
    final step = (points.length / 6).ceil().clamp(1, 1000);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY == 0 ? 1 : maxY * 1.15,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: tokens.borderSubtle, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (v, meta) => Text(
                _short(v),
                style: TextStyle(fontSize: 10, color: tokens.textMuted),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (v, meta) {
                final i = v.round();
                if (i < 0 || i >= points.length || i % step != 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    points[i].label,
                    style: TextStyle(fontSize: 10, color: tokens.textMuted),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            isCurved: true,
            color: color,
            barWidth: 3,
            dotData: const FlDotData(show: false),
            spots: [
              for (var i = 0; i < points.length; i++)
                FlSpot(i.toDouble(), points[i].value),
            ],
            // "Montanha": área preenchida em degradé.
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.45),
                  color.withValues(alpha: 0.02),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Barras finas ("palitos"), uma cor por categoria.
class _Sticks extends StatelessWidget {
  const _Sticks({required this.points, required this.palette});
  final List<ChartPoint> points;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final maxY = points.fold<double>(0, (m, p) => math.max(m, p.value));
    return BarChart(
      BarChartData(
        maxY: maxY == 0 ? 1 : maxY * 1.2,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: tokens.borderSubtle, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (v, meta) => Text(
                _short(v),
                style: TextStyle(fontSize: 10, color: tokens.textMuted),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (v, meta) {
                final i = v.round();
                if (i < 0 || i >= points.length) return const SizedBox.shrink();
                final label = points[i].label;
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    label.length > 8 ? '${label.substring(0, 7)}…' : label,
                    style: TextStyle(fontSize: 10, color: tokens.textMuted),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < points.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: points[i].value,
                  width: 10,
                  color: palette[i % palette.length],
                  borderRadius: BorderRadius.circular(5),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Cubos 3D: um por indicador, com altura relativa ao maior.
class _Cubes extends StatelessWidget {
  const _Cubes({required this.points, required this.palette});
  final List<ChartPoint> points;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final maxV = points.fold<double>(0, (m, p) => math.max(m, p.value));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < points.length; i++)
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  _short(points[i].value),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.bottomCenter,
                    heightFactor: maxV == 0
                        ? 0.05
                        : (points[i].value / maxV).clamp(0.05, 1.0),
                    child: CustomPaint(
                      painter: _CubePainter(palette[(i * 2) % palette.length]),
                      child: const SizedBox(width: double.infinity),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  points[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CubePainter extends CustomPainter {
  _CubePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final depth = math.min(14.0, size.width * 0.18);
    final w = math.min(56.0, size.width * 0.55);
    final left = (size.width - w - depth) / 2;
    final top = depth;
    final front = Rect.fromLTWH(left, top, w, size.height - top);
    final hsl = HSLColor.fromColor(color);
    final light = hsl
        .withLightness((hsl.lightness + 0.15).clamp(0, 1))
        .toColor();
    final dark = hsl
        .withLightness((hsl.lightness - 0.12).clamp(0, 1))
        .toColor();
    // Frente.
    canvas.drawRect(front, Paint()..color = color);
    // Topo.
    canvas.drawPath(
      Path()
        ..moveTo(left, top)
        ..lineTo(left + depth, 0)
        ..lineTo(left + w + depth, 0)
        ..lineTo(left + w, top)
        ..close(),
      Paint()..color = light,
    );
    // Lado.
    canvas.drawPath(
      Path()
        ..moveTo(left + w, top)
        ..lineTo(left + w + depth, 0)
        ..lineTo(left + w + depth, size.height - depth)
        ..lineTo(left + w, size.height)
        ..close(),
      Paint()..color = dark,
    );
  }

  @override
  bool shouldRepaint(_CubePainter old) => old.color != color;
}
