import 'dart:convert';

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
    String period,
  ) async {
    final doc = pw.Document();
    pw.Widget table(ReportTable t) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(height: 14),
        pw.Text(
          t.title,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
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
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignments: {
              for (var i = 0; i < t.columns.length; i++)
                i: t.columns[i].numeric
                    ? pw.Alignment.centerRight
                    : pw.Alignment.centerLeft,
            },
          ),
      ],
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(period, style: const pw.TextStyle(color: PdfColors.grey700)),
          pw.SizedBox(height: 12),
          pw.Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final s in report.stats)
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      s.label,
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                    pw.Text(
                      _stat(s),
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          for (final t in report.groups) table(t),
          table(report.details),
        ],
      ),
    );
    return doc.save();
  }
}
