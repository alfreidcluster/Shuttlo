import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/phone_formatter.dart';
import '../../../core/utils/whatsapp_helper.dart';
import '../../../core/widgets/primary_pill_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/booking.dart';
import '../../../data/models/court.dart';
import '../../../providers/database_provider.dart';
import 'booking_form_sheet.dart';

Future<void> showBookingDetailSheet(BuildContext context, Booking booking) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BookingDetailSheet(initialBooking: booking),
  );
}

class BookingDetailSheet extends ConsumerStatefulWidget {
  const BookingDetailSheet({super.key, required this.initialBooking});

  final Booking initialBooking;

  @override
  ConsumerState<BookingDetailSheet> createState() => _BookingDetailSheetState();
}

class _BookingDetailSheetState extends ConsumerState<BookingDetailSheet> {
  late Booking _booking;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _booking = widget.initialBooking;
  }

  Future<void> _markAsPaid() async {
    if (_booking.id == null) return;
    setState(() => _isBusy = true);
    try {
      final updated = await ref
          .read(bookingRepositoryProvider)
          .markAsPaid(_booking.id!);
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) {
        setState(() => _booking = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Nota ${_booking.receiptCode} ditandai Lunas.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _showPartialPaymentDialog() async {
    if (_booking.id == null) return;
    final added = await showDialog<int>(
      context: context,
      builder: (_) => _PartialPaymentDialog(
        remainingAmount: _booking.remainingAmount,
      ),
    );

    if (added == null || added <= 0) return;
    setState(() => _isBusy = true);
    try {
      final updated = await ref
          .read(bookingRepositoryProvider)
          .addPayment(_booking.id!, added);
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) {
        setState(() => _booking = updated);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _editBooking() async {
    final updated = await showBookingFormSheet(
      context,
      existingBooking: _booking,
    );
    if (updated != null && mounted) {
      setState(() => _booking = updated);
    }
  }

  Future<void> _cancelBooking() async {
    if (_booking.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan Booking?'),
        content: Text(
          'Jadwal ${_booking.customerName} (${_booking.receiptCode}) akan dibatalkan dan slot lapangan dibuka kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _isBusy = true);
    try {
      await ref.read(bookingRepositoryProvider).cancelBooking(_booking.id!);
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Booking ${_booking.receiptCode} dibatalkan.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _resolvedCourtName() {
    final courts = ref.read(courtsProvider).value ?? const <Court>[];
    for (final c in courts) {
      if (c.id == _booking.courtId) return c.name;
    }
    return 'Lapangan ${_booking.courtId}';
  }

  Future<void> _sendWhatsApp() async {
    final profile = await ref.read(hallProfileProvider.future);
    final launched = await WhatsAppHelper.sendReceipt(
      _booking,
      hallName: profile.hallName,
      paymentInfo: profile.paymentInfo,
      courtName: _resolvedCourtName(),
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak dapat membuka WhatsApp di perangkat ini.'),
        ),
      );
    }
  }

  Future<void> _shareReceipt() async {
    try {
      final profile = await ref.read(hallProfileProvider.future);
      await WhatsAppHelper.shareReceipt(
        _booking,
        hallName: profile.hallName,
        paymentInfo: profile.paymentInfo,
        courtName: _resolvedCourtName(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan nota: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hallProfileAsync = ref.watch(hallProfileProvider);
    final courtsAsync = ref.watch(courtsProvider);
    final hallName = hallProfileAsync.hasValue
        ? hallProfileAsync.value!.hallName
        : AppDatabase.defaultHallName;
    final courts = courtsAsync.value ?? const <Court>[];
    String courtName = 'Lapangan ${_booking.courtId}';
    for (final c in courts) {
      if (c.id == _booking.courtId) {
        courtName = c.name;
        break;
      }
    }
    final parsedDate = AppDateFormatter.parseDateKey(_booking.date);
    final timeRange = AppDateFormatter.formatHourRange(
      _booking.startHour,
      _booking.endHour,
    );

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderDashed,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Nota & Bayar',
                        style: AppTypography.headingScreen,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: _isBusy ? null : _editBooking,
                          tooltip: 'Ubah Booking',
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          onPressed: _isBusy ? null : _cancelBooking,
                          tooltip: 'Batalkan Booking',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.danger,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: 'Tutup',
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hallName,
                                  style: AppTypography.bodyCaption.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _booking.receiptCode,
                                  style: AppTypography.headingCard.copyWith(
                                    fontFeatures: AppTypography.tabularFeatures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge(
                            status: _booking.paymentStatus,
                            large: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const _DashedReceiptDivider(),
                      const SizedBox(height: 16),
                      _ReceiptRow(
                        label: 'Pemesan',
                        value: _booking.customerName,
                      ),
                      const SizedBox(height: 8),
                      _ReceiptRow(
                        label: 'No. WhatsApp',
                        value: PhoneFormatter.formatDisplay(
                          _booking.customerPhone,
                        ),
                        tabular: true,
                      ),
                      const SizedBox(height: 8),
                      _ReceiptRow(label: 'Lapangan', value: courtName),
                      const SizedBox(height: 8),
                      _ReceiptRow(
                        label: 'Tanggal',
                        value: AppDateFormatter.formatFullDay(parsedDate),
                      ),
                      const SizedBox(height: 8),
                      _ReceiptRow(
                        label: 'Jam Main',
                        value: '$timeRange (${_booking.duration} jam)',
                        tabular: true,
                      ),
                      if (_booking.notes != null &&
                          _booking.notes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _ReceiptRow(
                          label: 'Catatan',
                          value: _booking.notes!.trim(),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const _DashedReceiptDivider(),
                      const SizedBox(height: 16),
                      _ReceiptRow(
                        label:
                            'Tarif (${_booking.duration} × ${CurrencyFormatter.format(_booking.hourlyRate)})',
                        value: CurrencyFormatter.format(_booking.totalAmount),
                        tabular: true,
                      ),
                      const SizedBox(height: 8),
                      _ReceiptRow(
                        label: 'Sudah Dibayar (DP)',
                        value: CurrencyFormatter.format(_booking.dpAmount),
                        tabular: true,
                        valueColor: AppColors.lunasText,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Sisa Bayar',
                              style: AppTypography.headingCard,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                CurrencyFormatter.format(
                                  _booking.remainingAmount,
                                ),
                                style: AppTypography.headingScreen.copyWith(
                                  color: _booking.remainingAmount > 0
                                      ? AppColors.danger
                                      : AppColors.lunasText,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!_booking.isPaidOff) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isBusy
                                    ? null
                                    : _showPartialPaymentDialog,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.add_card_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Cicil / DP',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isBusy ? null : _markAsPaid,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.lunasText,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text(
                                  'Tandai Lunas',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                PrimaryPillButton(
                  label: 'Kirim Nota WhatsApp',
                  icon: Icons.chat_bubble_outline_rounded,
                  onPressed: _sendWhatsApp,
                ),
                const SizedBox(height: 10),
                SecondaryPillButton(
                  label: 'Bagikan / Simpan Nota',
                  icon: Icons.share_outlined,
                  onPressed: _shareReceipt,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    this.tabular = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool tabular;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(label, style: AppTypography.bodySecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 5,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.bodyDefault.copyWith(
              color: valueColor ?? AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontFeatures: tabular ? AppTypography.tabularFeatures : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedReceiptDivider extends StatelessWidget {
  const _DashedReceiptDivider();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(double.infinity, 1),
      painter: _DashedLinePainter(),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.borderDashed
      ..strokeWidth = 1.2;
    const dashWidth = 6.0;
    const dashSpace = 4.0;
    double startX = 0;
    while (startX < size.width) {
      canvas.drawLine(
        Offset(startX, 0),
        Offset((startX + dashWidth).clamp(0, size.width), 0),
        paint,
      );
      startX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PartialPaymentDialog extends StatefulWidget {
  const _PartialPaymentDialog({required this.remainingAmount});

  final int remainingAmount;

  @override
  State<_PartialPaymentDialog> createState() => _PartialPaymentDialogState();
}

class _PartialPaymentDialogState extends State<_PartialPaymentDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.remainingAmount.toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Pembayaran'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sisa tagihan: ${CurrencyFormatter.format(widget.remainingAmount)}',
            style: AppTypography.bodySecondary,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nominal Tambahan (Rp)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            final amt = CurrencyFormatter.parseDigits(_controller.text);
            if (amt > 0) {
              Navigator.of(context).pop(amt);
            }
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
