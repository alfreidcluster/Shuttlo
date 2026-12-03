import 'package:intl/intl.dart';

abstract final class CurrencyFormatter {
  static final NumberFormat _rupiah = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String format(int amount) => _rupiah.format(amount);

  static String formatCompact(int amount) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1000000) {
      final jt = abs / 1000000;
      final str = jt % 1 == 0 ? jt.toInt().toString() : jt.toStringAsFixed(1);
      return '${sign}Rp ${str.replaceAll('.', ',')}jt';
    }
    if (abs >= 1000) {
      return '${sign}Rp ${(abs / 1000).round()}rb';
    }
    return format(amount);
  }

  static int parseDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }
}
