import 'package:intl/intl.dart';

/// Formatação de valores para a UI (AOA, datas em Africa/Luanda, códigos).
class Formats {
  Formats._();

  static final NumberFormat _money = NumberFormat('#,##0.00', 'pt_PT');
  static final DateFormat _date = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTime = DateFormat('dd/MM/yyyy HH:mm');
  static final DateFormat _time = DateFormat('HH:mm');
  static final DateFormat _month = DateFormat('MMMM yyyy', 'pt_PT');
  static final DateFormat _iso = DateFormat('yyyy-MM-dd');

  /// Angola usa WAT (UTC+1), sem hora de verão.
  static DateTime toLuanda(DateTime dateTime) {
    return dateTime.toUtc().add(const Duration(hours: 1));
  }

  static DateTime nowLuanda() => toLuanda(DateTime.now());

  static final NumberFormat _integer = NumberFormat('#,##0', 'pt_PT');

  /// Espaço fino (U+202F) nos milhares, como pede o design system.
  static String _thin(String value) =>
      value.replaceAll('\u00A0', '\u202F').replaceAll(' ', '\u202F');

  /// `1 250 000,00 AOA`. Os negativos levam o `−` tipográfico.
  static String money(num value, {bool withSymbol = true}) {
    final formatted = _thin(_money.format(value.abs()));
    final sign = value < 0 ? '−' : '';
    return withSymbol ? '$sign$formatted AOA' : '$sign$formatted';
  }

  /// `+12 500,00` / `−12 500,00`, sem unidade (para colunas "Valor (AOA)").
  static String signedMoney(num value) =>
      '${value < 0 ? '−' : '+'}${money(value.abs(), withSymbol: false)}';

  /// `1 284`, com espaço fino nos milhares.
  static String integer(num value) {
    final formatted = _thin(_integer.format(value.abs()));
    return value < 0 ? '−$formatted' : formatted;
  }

  /// Percentagem com uma casa decimal e vírgula: `12,4%`.
  static String percent(double value, {int decimals = 1}) =>
      '${value.toStringAsFixed(decimals).replaceAll('.', ',')}%';

  /// Versão compacta para KPIs: `1,25 M AOA`.
  static String compactMoney(num value) {
    final abs = value.abs();
    final sign = value < 0 ? '−' : '';
    if (abs >= 1000000) {
      return '$sign${(abs / 1000000).toStringAsFixed(2).replaceAll('.', ',')} M AOA';
    }
    if (abs >= 1000) {
      return '$sign${(abs / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil AOA';
    }
    return money(value);
  }

  static String date(DateTime? value) {
    if (value == null) return '—';
    return _date.format(toLuanda(value));
  }

  static String dateTime(DateTime? value) {
    if (value == null) return '—';
    return _dateTime.format(toLuanda(value));
  }

  static String time(DateTime? value) {
    if (value == null) return '—';
    return _time.format(toLuanda(value));
  }

  static String month(DateTime value) {
    final label = _month.format(toLuanda(value));
    return label.isEmpty ? label : label[0].toUpperCase() + label.substring(1);
  }

  static String isoDate(DateTime value) => _iso.format(toLuanda(value));

  static String relative(DateTime? value) {
    if (value == null) return '—';
    final now = DateTime.now().toUtc();
    final diff = now.difference(value.toUtc());
    if (diff.inSeconds < 60) return 'agora';
    if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'há ${diff.inHours} h';
    if (diff.inDays == 1) return 'ontem';
    if (diff.inDays < 7) return 'há ${diff.inDays} dias';
    return date(value);
  }

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  static String statusLabel(String value) {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return '—';
    final words = cleaned.replaceAll('_', ' ').toLowerCase().split(' ');
    return words
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  static double parseAmount(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\s\u00A0\u202F]'), '')
        .replaceAll('AOA', '')
        .replaceAll('Kz', '')
        .replaceAll('−', '-')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    return double.tryParse(cleaned) ?? 0;
  }
}
