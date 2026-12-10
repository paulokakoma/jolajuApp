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

  /// `1 250 000,00 Kz`
  static String money(num value, {bool withSymbol = true}) {
    final formatted = _money.format(value);
    return withSymbol ? '$formatted Kz' : formatted;
  }

  /// Versão compacta para KPIs: `1,25 M Kz`.
  static String compactMoney(num value) {
    final abs = value.abs();
    if (abs >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(2)} M Kz';
    }
    if (abs >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)} mil Kz';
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
        .map((word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  static double parseAmount(String raw) {
    final cleaned = raw
        .replaceAll(' ', '')
        .replaceAll('Kz', '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    return double.tryParse(cleaned) ?? 0;
  }
}
