import 'package:intl/intl.dart';

class AppFormatters {
  static final NumberFormat _currency = NumberFormat.currency(
    locale: 'es_MX',
    symbol: '\$',
    decimalDigits: 2,
  );

  static const List<String> _mesesCortos = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  static const List<String> _diasCortos = [
    'lun',
    'mar',
    'mié',
    'jue',
    'vie',
    'sáb',
    'dom',
  ];

  static String currency(double amount) => _currency.format(amount);

  static String shortDate(DateTime date) {
    final local = date.toLocal();
    final dayName = _diasCortos[local.weekday - 1];
    final monthName = _mesesCortos[local.month - 1];
    return '$dayName ${local.day} $monthName';
  }

  static String time12h(DateTime date) {
    final local = date.toLocal();
    final hour24 = local.hour;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  static String dateTime(DateTime date) =>
      '${shortDate(date)}, ${time12h(date)}';
}
