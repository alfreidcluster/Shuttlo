abstract final class PhoneFormatter {
  /// Normalizes Indonesian phone numbers to international format without '+',
  /// e.g. `0812-3456-7890` -> `6281234567890`, `+62812...` -> `62812...`.
  static String normalize(String input) {
    var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    }
    return digits;
  }

  /// Formats a stored/normalized phone number for clean human display.
  static String formatDisplay(String phone) {
    final normalized = normalize(phone);
    if (normalized.isEmpty) return '-';
    final local = normalized.startsWith('62')
        ? '0${normalized.substring(2)}'
        : normalized;
    if (local.length >= 10) {
      return '${local.substring(0, 4)}-${local.substring(4, 8)}-${local.substring(8)}';
    }
    return local;
  }
}
