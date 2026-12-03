import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/database/app_database.dart';
import '../../data/models/booking.dart';
import '../widgets/status_badge.dart';
import 'currency_formatter.dart';
import 'date_formatter.dart';
import 'phone_formatter.dart';

abstract final class WhatsAppHelper {
  static String buildReceiptText(
    Booking booking, {
    String hallName = AppDatabase.defaultHallName,
    String paymentInfo = AppDatabase.defaultPaymentInfo,
    String? courtName,
  }) {
    final effectiveHallName = hallName.trim().isEmpty
        ? AppDatabase.defaultHallName
        : hallName.trim();
    final trimmedPaymentInfo = paymentInfo.trim();

    final date = AppDateFormatter.parseDateKey(booking.date);
    final dateLabel = AppDateFormatter.formatFullDay(date);
    final start = AppDateFormatter.formatHour(booking.startHour);
    final end = AppDateFormatter.formatHour(booking.endHour);
    final effectiveCourtName = (courtName != null && courtName.trim().isNotEmpty)
        ? courtName.trim()
        : 'Lapangan ${booking.courtId}';

    final totalFormatted = CurrencyFormatter.format(booking.totalAmount);
    final dpFormatted = CurrencyFormatter.format(booking.dpAmount);
    final remainingFormatted =
        CurrencyFormatter.format(booking.remainingAmount);
    final remainingLine = booking.remainingAmount > 0
        ? '• Sisa Bayar: *$remainingFormatted*'
        : '• Sisa Bayar: $remainingFormatted';

    final statusText = switch (booking.paymentStatus) {
      PaymentStatus.lunas => '*LUNAS* ✅',
      PaymentStatus.dp => '*DP* ⏳',
      PaymentStatus.belumBayar => '*BELUM BAYAR* ❗',
    };

    final lines = <String>[
      '*${effectiveHallName.toUpperCase()}*',
      '_Nota Booking · ${booking.receiptCode}_',
      '',
      '*Detail Jadwal*',
      '• Pelanggan: *${booking.customerName}*',
      '• Lapangan: *$effectiveCourtName*',
      '• Tanggal: $dateLabel',
      '• Jam: $start – $end (${booking.duration} jam)',
      '',
      '*Rincian Pembayaran*',
      '• Total: $totalFormatted',
      '• Dibayar: $dpFormatted',
      remainingLine,
      '• Status: $statusText',
    ];

    final notes = booking.notes?.trim() ?? '';
    if (notes.isNotEmpty) {
      lines.add('');
      lines.add('Catatan: _${notes}_');
    }

    if (!booking.isPaidOff && trimmedPaymentInfo.isNotEmpty) {
      lines.add('');
      lines.add('*Info Pelunasan:*');
      lines.add(trimmedPaymentInfo);
    }

    lines.add('');
    lines.add('Terima kasih telah bermain di *$effectiveHallName*!');
    return lines.join('\n');
  }

  static Uri? buildReceiptUri(
    Booking booking, {
    String hallName = AppDatabase.defaultHallName,
    String paymentInfo = AppDatabase.defaultPaymentInfo,
    String? courtName,
  }) {
    final normalized = PhoneFormatter.normalize(booking.customerPhone);
    if (normalized.isEmpty) return null;
    final text = Uri.encodeComponent(
      buildReceiptText(
        booking,
        hallName: hallName,
        paymentInfo: paymentInfo,
        courtName: courtName,
      ),
    );
    return Uri.parse('https://wa.me/$normalized?text=$text');
  }

  static Uri? buildDirectChatUri(String phone, {String? name}) {
    final normalized = PhoneFormatter.normalize(phone);
    if (normalized.isEmpty) return null;
    final greeting = name != null && name.trim().isNotEmpty
        ? '?text=${Uri.encodeComponent('Halo Kak $name, ini dari admin GOR Shuttlo.')}'
        : '';
    return Uri.parse('https://wa.me/$normalized$greeting');
  }

  static Future<bool> sendReceipt(
    Booking booking, {
    String hallName = AppDatabase.defaultHallName,
    String paymentInfo = AppDatabase.defaultPaymentInfo,
    String? courtName,
  }) async {
    final uri = buildReceiptUri(
      booking,
      hallName: hallName,
      paymentInfo: paymentInfo,
      courtName: courtName,
    );
    if (uri == null) return false;
    try {
      return await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openDirectChat(String phone, {String? name}) async {
    final uri = buildDirectChatUri(phone, name: name);
    if (uri == null) return false;
    try {
      return await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (_) {
      return false;
    }
  }

  static Future<void> shareReceipt(
    Booking booking, {
    String hallName = AppDatabase.defaultHallName,
    String paymentInfo = AppDatabase.defaultPaymentInfo,
    String? courtName,
  }) async {
    final text = buildReceiptText(
      booking,
      hallName: hallName,
      paymentInfo: paymentInfo,
      courtName: courtName,
    );
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'Nota Shuttlo ${booking.receiptCode}',
      ),
    );
  }
}
