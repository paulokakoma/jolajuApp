import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formats.dart';
import 'reports_repository.dart';

/// Exporta um relatório calculado na base local (offline-first): CSV ou PDF,
/// gerados neste computador, sem servidor.
class ReportExport {
  static String _stat(ReportStat s) => switch (s.format) {
    StatFormat.money => Formats.money(s.value),
    StatFormat.percent => Formats.percent(s.value),
    StatFormat.integer => Formats.integer(s.value),
  };

  static String _cell(String v) =>
      v.contains(RegExp(r'[;"\n]')) ? '"${v.replaceAll('"', '""')}"' : v;

  /// CSV com `;` (abre direto no Excel em português), em UTF-8 com BOM.
  static List<int> csv(LocalReport report, String title, String period) {
    final out = StringBuffer()
      ..writeln(_cell(title))
      ..writeln(_cell(period))
      ..writeln();
    for (final s in report.stats) {
      out.writeln('${_cell(s.label)};${_cell(_stat(s))}');
    }
    for (final t in [...report.groups, report.details]) {
      out
        ..writeln()
        ..writeln(_cell(t.title))
        ..writeln(t.columns.map((c) => _cell(c.label)).join(';'));
      for (final row in t.rows) {
        out.writeln(row.map(_cell).join(';'));
      }
    }
    return [0xEF, 0xBB, 0xBF, ...utf8.encode(out.toString())];
  }

  static Future<List<int>> pdf(
    LocalReport report,
    String title,
    String period, {
    List<int>? logo,
    int accent = 0xFF1565F5,
    List<(String kind, String title, List<(String, double)> points)> charts =
        const [],
  }) async {
    // Letra com acentos (a Helvetica do PDF não tem ã, ç, é…).
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    final color = PdfColor.fromInt(accent);
    final palette = _palette(accent);
    final logoImage = logo == null
        ? null
        : pw.MemoryImage(Uint8List.fromList(logo));

    pw.Widget table(ReportTable t) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(height: 14),
        pw.Text(
          t.title,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
        pw.SizedBox(height: 6),
        if (t.rows.isEmpty)
          pw.Text('Sem dados no período.')
        else
          pw.TableHelper.fromTextArray(
            headers: [for (final c in t.columns) c.label],
            data: t.rows,
            headerStyle: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: color),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            cellAlignments: {
              for (var i = 0; i < t.columns.length; i++)
                i: t.columns[i].numeric
                    ? pw.Alignment.centerRight
                    : pw.Alignment.centerLeft,
            },
          ),
      ],
    );

    // Cabeçalho com o logótipo e a cor do relatório.
    pw.Widget header(pw.Context context) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: color,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        children: [
          if (logoImage != null)
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Image(logoImage, height: 30),
            ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.Text(
                  period,
                  style: const pw.TextStyle(color: PdfColors.white),
                ),
                // Numa linha própria: ao lado do período sobrepunha-se.
                pw.Text(
                  'Jolaju · Página ${context.pageNumber}/${context.pagesCount}',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: header,
        build: (context) => [
          pw.Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final s in report.stats)
                pw.Container(
                  width: 120,
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    border: pw.Border(
                      left: pw.BorderSide(color: color, width: 3),
                    ),
                    color: PdfColors.grey100,
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        s.label,
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.Text(
                        _stat(s),
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          for (final (kind, chartTitle, points) in charts)
            if (points.isNotEmpty)
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 14),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      chartTitle,
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: color,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.SizedBox(
                      height: 170,
                      child: _chart(kind, points, color, palette),
                    ),
                  ],
                ),
              ),
          for (final t in report.groups) table(t),
          table(report.details),
        ],
      ),
    );
    return doc.save();
  }

  static List<PdfColor> _palette(int accent) {
    final base = PdfColor.fromInt(accent);
    final hsv = PdfColorHsv.fromRgb(base.red, base.green, base.blue);
    return [
      for (var i = 0; i < 10; i++)
        PdfColorHsv(
          (hsv.hue + i * 36) % 360,
          hsv.saturation.clamp(0.55, 1.0),
          (0.75 - (i % 3) * 0.1).clamp(0.4, 0.9),
        ),
    ];
  }

  static String _axis(num v) => v >= 1000
      ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1).replaceAll('.', ',')} mil'
      : v.round().toString();

  /// Rótulos do eixo X. Com um só ponto o eixo ficava com amplitude zero
  /// (divisão por zero no PDF): junta-se uma posição vazia.
  static List<String> _labels(List<(String, double)> points) {
    final labels = [for (final p in points) p.$1];
    if (labels.length < 2) labels.add('');
    return labels;
  }

  /// Marcas do eixo Y em números redondos (1, 2, 2,5 ou 5 × 10ⁿ).
  static List<double> _ticks(double max) {
    if (max <= 0) return [0, 1, 2, 3, 4];
    final raw = max / 4;
    final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor());
    final step = [
      1,
      2,
      2.5,
      5,
      10,
    ].map((m) => m * magnitude).firstWhere((s) => s >= raw).toDouble();
    final count = (max / step).ceil() + 1;
    return [for (var i = 0; i <= count; i++) step * i];
  }

  static pw.Widget _chart(
    String kind,
    List<(String, double)> points,
    PdfColor color,
    List<PdfColor> palette,
  ) {
    final max = points.fold<double>(0, (m, p) => p.$2 > m ? p.$2 : m);
    switch (kind) {
      case 'pie':
        return pw.Chart(
          grid: pw.PieGrid(),
          datasets: [
            for (var i = 0; i < points.length; i++)
              pw.PieDataSet(
                legend: points[i].$1,
                value: points[i].$2,
                color: palette[i % palette.length],
                legendStyle: const pw.TextStyle(fontSize: 8),
              ),
          ],
        );
      case 'area':
        return pw.Chart(
          grid: pw.CartesianGrid(
            xAxis: pw.FixedAxis.fromStrings(
              _labels(points),
              marginStart: 10,
              marginEnd: 10,
              textStyle: const pw.TextStyle(fontSize: 6),
            ),
            yAxis: pw.FixedAxis(
              _ticks(max),
              format: _axis,
              divisions: true,
              textStyle: const pw.TextStyle(fontSize: 7),
            ),
          ),
          datasets: [
            pw.LineDataSet(
              isCurved: true,
              drawPoints: false,
              drawSurface: true,
              color: color,
              surfaceColor: color,
              surfaceOpacity: 0.25,
              data: [
                for (var i = 0; i < points.length; i++)
                  pw.PointChartValue(i.toDouble(), points[i].$2),
              ],
            ),
          ],
        );
      case 'cubes':
        // Cubos: frente na cor e lado mais escuro.
        return pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < points.length; i++)
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.Text(
                      _axis(points[i].$2),
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          width: 34,
                          height: max == 0
                              ? 6
                              : (points[i].$2 / max * 120).clamp(6, 120),
                          color: palette[(i * 2) % palette.length],
                        ),
                        pw.Container(
                          width: 7,
                          height: max == 0
                              ? 5
                              : (points[i].$2 / max * 120 - 4).clamp(5, 116),
                          color: palette[(i * 2) % palette.length].shade(0.3),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      points[i].$1,
                      style: const pw.TextStyle(fontSize: 7),
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
          ],
        );
      default: // sticks
        return pw.Chart(
          grid: pw.CartesianGrid(
            xAxis: pw.FixedAxis.fromStrings(
              _labels(points),
              marginStart: 18,
              marginEnd: 18,
              textStyle: const pw.TextStyle(fontSize: 6),
            ),
            yAxis: pw.FixedAxis(
              _ticks(max),
              format: _axis,
              divisions: true,
              textStyle: const pw.TextStyle(fontSize: 7),
            ),
          ),
          datasets: [
            for (var i = 0; i < points.length; i++)
              pw.BarDataSet(
                color: palette[i % palette.length],
                width: 9,
                data: [pw.PointChartValue(i.toDouble(), points[i].$2)],
              ),
          ],
        );
    }
  }
}
