import 'package:intl/intl.dart';

class Formatters {
  Formatters._();

  static final NumberFormat _currency = NumberFormat.currency(
    locale: 'pt_PT',
    symbol: 'Kz',
    decimalDigits: 2,
  );

  static final DateFormat _date = DateFormat('dd/MM/yyyy', 'pt_PT');
  static final DateFormat _dateTime = DateFormat('dd/MM/yyyy HH:mm', 'pt_PT');
  static final DateFormat _time = DateFormat('HH:mm', 'pt_PT');
  static final DateFormat _dayMonth = DateFormat('d MMM', 'pt_PT');
  static final DateFormat _monthYear = DateFormat('MMMM yyyy', 'pt_PT');

  static String money(num value) => _currency.format(value);

  static final NumberFormat _integer = NumberFormat.decimalPattern('pt_PT');

  static String integer(num value) => _integer.format(value);

  /// Percentagem com uma casa decimal e vírgula: `12,4%`.
  static String percent(double value, {int decimals = 1}) =>
      '${value.toStringAsFixed(decimals).replaceAll('.', ',')}%';

  static String compactMoney(num value) {
    if (value.abs() >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1).replaceAll('.', ',')} M Kz';
    }
    if (value.abs() >= 1000) {
      return '${(value / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil Kz';
    }
    return money(value);
  }

  static String date(DateTime? value) =>
      value == null ? '—' : _date.format(value.toLocal());

  static String dateTime(DateTime? value) =>
      value == null ? '—' : _dateTime.format(value.toLocal());

  static String time(DateTime? value) =>
      value == null ? '—' : _time.format(value.toLocal());

  static String dayMonth(DateTime? value) =>
      value == null ? '—' : _dayMonth.format(value.toLocal());

  static String monthYear(DateTime? value) =>
      value == null ? '—' : _monthYear.format(value.toLocal());

  static String relative(DateTime? value) {
    if (value == null) return '—';
    final now = DateTime.now();
    final local = value.toLocal();
    final difference = now.difference(local);
    if (difference.inMinutes < 1) return 'agora';
    if (difference.inMinutes < 60) return 'há ${difference.inMinutes} min';
    if (difference.inHours < 24) return 'há ${difference.inHours} h';
    if (difference.inDays == 1) return 'ontem';
    if (difference.inDays < 7) return 'há ${difference.inDays} dias';
    return date(local);
  }

  static String greeting(DateTime now) {
    if (now.hour < 12) return 'Bom dia';
    if (now.hour < 19) return 'Boa tarde';
    return 'Boa noite';
  }

  static String daysUntil(DateTime target, {DateTime? from}) {
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(target.year, target.month, target.day);
    return day.difference(today).inDays.toString();
  }

  static String signedMoney(num value) {
    final prefix = value >= 0 ? '+' : '−';
    return '$prefix${money(value.abs())}';
  }
}
