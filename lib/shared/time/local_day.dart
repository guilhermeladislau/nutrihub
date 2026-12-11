/// Utilitarios de "dia local" (sem hora), usados pelo diario alimentar.
abstract final class LocalDay {
  /// Meia-noite local de [moment].
  static DateTime of(DateTime moment) {
    final local = moment.isUtc ? moment.toLocal() : moment;
    return DateTime(local.year, local.month, local.day);
  }

  /// Chave `YYYY-MM-DD`.
  static String key(DateTime day) {
    final d = of(day);
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-$mm-$dd';
  }

  static DateTime parse(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static DateTime addDays(DateTime day, int days) {
    final d = of(day);
    return DateTime(d.year, d.month, d.day + days);
  }

  static bool isSameDay(DateTime a, DateTime b) => key(a) == key(b);

  /// Segunda-feira da semana de [day].
  static DateTime startOfWeek(DateTime day) {
    final d = of(day);
    return addDays(d, -(d.weekday - DateTime.monday));
  }

  static const List<String> _weekdaysShort = [
    'SEG',
    'TER',
    'QUA',
    'QUI',
    'SEX',
    'SÁB',
    'DOM',
  ];

  static const List<String> _months = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  static String weekdayShort(DateTime day) => _weekdaysShort[day.weekday - 1];

  /// `Hoje`, `Ontem`, `Amanhã` ou `qua, 9 dez`.
  static String relativeLabel(DateTime day, {required DateTime today}) {
    final diff = of(day).difference(of(today)).inDays;
    if (diff == 0) {
      return 'Hoje';
    }
    if (diff == -1) {
      return 'Ontem';
    }
    if (diff == 1) {
      return 'Amanhã';
    }
    return '${weekdayShort(day).toLowerCase()}, ${day.day} ${_months[day.month - 1]}';
  }
}
