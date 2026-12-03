import 'package:intl/intl.dart';

abstract final class AppDateFormatter {
  static String toDateKey(DateTime date) =>
      DateFormat('yyyy-MM-dd').format(date);

  static DateTime parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return DateTime.now();
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final day = int.tryParse(parts[2]) ?? DateTime.now().day;
    return DateTime(year, month, day);
  }

  static String toMonthKey(DateTime date) =>
      DateFormat('yyyy-MM').format(date);

  static String formatFullDay(DateTime date) =>
      DateFormat('EEEE, d MMM yyyy', 'id_ID').format(date);

  static String formatShortDate(DateTime date) =>
      DateFormat('d MMM yyyy', 'id_ID').format(date);

  static String formatCompactDate(DateTime date) =>
      DateFormat('d MMM', 'id_ID').format(date);

  static String formatMonthYear(DateTime date) =>
      DateFormat('MMMM yyyy', 'id_ID').format(date);

  static String formatHour(int hour) =>
      '${hour.toString().padLeft(2, '0')}:00';

  static String formatHourRange(int startHour, int endHour) =>
      '${formatHour(startHour)} - ${formatHour(endHour)}';

  static String formatDayInitial(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'S';
      case DateTime.tuesday:
        return 'S';
      case DateTime.wednesday:
        return 'R';
      case DateTime.thursday:
        return 'K';
      case DateTime.friday:
        return 'J';
      case DateTime.saturday:
        return 'S';
      case DateTime.sunday:
        return 'M';
      default:
        return '';
    }
  }
}
