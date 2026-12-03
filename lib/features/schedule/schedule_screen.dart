import 'dart:ui' show PathMetric;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/database/app_database.dart';
import '../../data/models/booking.dart';
import '../../data/models/court.dart';
import '../../providers/booking_provider.dart';
import '../../providers/database_provider.dart';
import 'widgets/booking_detail_sheet.dart';
import 'widgets/booking_form_sheet.dart';

class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final selectedCourt = ref.watch(selectedCourtProvider);
    final activeCourtsAsync = ref.watch(activeCourtsProvider);
    final hoursAsync = ref.watch(operatingHoursProvider);
    final bookingsAsync = ref.watch(scheduleBookingsProvider);

    final activeCourts = activeCourtsAsync.value ?? const <Court>[];
    final effectiveCourtId = activeCourts.isEmpty
        ? selectedCourt
        : (activeCourts.any((c) => c.id == selectedCourt)
            ? selectedCourt
            : activeCourts.first.id);
    final hours = hoursAsync.value ??
        (
          openHour: AppDatabase.defaultOpenHour,
          closeHour: AppDatabase.defaultCloseHour,
        );

    final now = DateTime.now();
    final isToday = selectedDate.year == now.year &&
        selectedDate.month == now.month &&
        selectedDate.day == now.day;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jadwal Lapangan', style: AppTypography.headingScreen),
                  if (!isToday)
                    TextButton(
                      onPressed: () =>
                          ref.read(selectedDateProvider.notifier).resetToday(),
                      child: const Text('Hari Ini'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _DateSelectorBar(
                date: selectedDate,
                onPrev: () =>
                    ref.read(selectedDateProvider.notifier).shiftDays(-1),
                onNext: () =>
                    ref.read(selectedDateProvider.notifier).shiftDays(1),
                onPickDate: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate,
                    firstDate: DateTime(2024),
                    lastDate: DateTime(2030),
                  );
                  if (picked != null) {
                    ref.read(selectedDateProvider.notifier).setDate(picked);
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            if (activeCourts.isNotEmpty)
              _CourtSelectorStrip(
                courts: activeCourts,
                selectedCourtId: effectiveCourtId,
                onSelectCourt: (courtId) =>
                    ref.read(selectedCourtProvider.notifier).setCourt(courtId),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: bookingsAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
                error: (err, _) => Center(
                  child: Text('Gagal memuat jadwal: $err'),
                ),
                data: (bookings) {
                  final items = _buildTimelineSlots(
                    bookings,
                    openHour: hours.openHour,
                    closeHour: hours.closeHour,
                  );
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final slot = items[index];
                      if (slot.booking != null) {
                        return _BookedTimelineRow(
                          booking: slot.booking!,
                          onTap: () =>
                              showBookingDetailSheet(context, slot.booking!),
                        );
                      }
                      return _EmptyTimelineRow(
                        hour: slot.startHour,
                        onTap: () => showBookingFormSheet(
                          context,
                          initialDate: selectedDate,
                          initialCourtId: effectiveCourtId,
                          initialStartHour: slot.startHour,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_TimelineSlot> _buildTimelineSlots(
    List<Booking> bookings, {
    required int openHour,
    required int closeHour,
  }) {
    final slots = <_TimelineSlot>[];
    var hour = openHour;
    while (hour < closeHour) {
      Booking? match;
      for (final b in bookings) {
        if (b.startHour <= hour && b.endHour > hour) {
          match = b;
          break;
        }
      }

      if (match != null && match.startHour == hour) {
        slots.add(_TimelineSlot(startHour: hour, booking: match));
        hour = match.endHour > hour ? match.endHour : hour + 1;
      } else if (match != null) {
        hour = match.endHour > hour ? match.endHour : hour + 1;
      } else {
        slots.add(_TimelineSlot(startHour: hour));
        hour++;
      }
    }
    return slots;
  }
}

class _CourtSelectorStrip extends StatelessWidget {
  const _CourtSelectorStrip({
    required this.courts,
    required this.selectedCourtId,
    required this.onSelectCourt,
  });

  final List<Court> courts;
  final int selectedCourtId;
  final ValueChanged<int> onSelectCourt;

  Widget _buildPill(Court court, {bool expand = true}) {
    final active = selectedCourtId == court.id;
    final pill = InkWell(
      onTap: () => onSelectCourt(court.id),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: BoxConstraints(
          minHeight: 48,
          minWidth: expand ? 0 : 76,
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? AppColors.primary : AppColors.borderSubtle,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            court.shortLabel,
            style: AppTypography.bodyDefault.copyWith(
              color: active ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
    return pill;
  }

  @override
  Widget build(BuildContext context) {
    if (courts.length <= 4) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: List.generate(courts.length, (index) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index < courts.length - 1 ? 8 : 0,
                ),
                child: _buildPill(courts[index], expand: true),
              ),
            );
          }),
        ),
      );
    }

    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: courts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) =>
            _buildPill(courts[index], expand: false),
      ),
    );
  }
}

class _TimelineSlot {
  const _TimelineSlot({required this.startHour, this.booking});

  final int startHour;
  final Booking? booking;
}

class _DateSelectorBar extends StatelessWidget {
  const _DateSelectorBar({
    required this.date,
    required this.onPrev,
    required this.onNext,
    required this.onPickDate,
  });

  final DateTime date;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrev,
            tooltip: 'Hari sebelumnya',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: InkWell(
              onTap: onPickDate,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        AppDateFormatter.formatFullDay(date),
                        style: AppTypography.bodyDefault.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onNext,
            tooltip: 'Hari berikutnya',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _EmptyTimelineRow extends StatelessWidget {
  const _EmptyTimelineRow({
    required this.hour,
    required this.onTap,
  });

  final int hour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            AppDateFormatter.formatHour(hour),
            style: AppTypography.bodyCaption.copyWith(
              color: AppColors.textMuted,
              fontFeatures: AppTypography.tabularFeatures,
            ),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: CustomPaint(
              painter: _DashedRectPainter(
                color: AppColors.borderDashed,
                radius: 14,
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.slotEmpty,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Kosong · + Pesan',
                      style: AppTypography.bodyDefault.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    const Icon(
                      Icons.add_circle_outline_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BookedTimelineRow extends StatelessWidget {
  const _BookedTimelineRow({
    required this.booking,
    required this.onTap,
  });

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final range =
        AppDateFormatter.formatHourRange(booking.startHour, booking.endHour);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 52,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppDateFormatter.formatHour(booking.startHour),
                  style: AppTypography.bodyCaption.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                ),
                if (booking.duration > 1)
                  Text(
                    AppDateFormatter.formatHour(booking.endHour),
                    style: AppTypography.labelBadge.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: AppTypography.tabularFeatures,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: BoxConstraints(
                minHeight: booking.duration > 1 ? 82 : 60,
              ),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primaryActiveBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.customerName,
                          style: AppTypography.headingCard,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$range (${booking.duration} jam) • ${booking.receiptCode}',
                          style: AppTypography.bodyCaption.copyWith(
                            color: AppColors.textSecondary,
                            fontFeatures: AppTypography.tabularFeatures,
                          ),
                        ),
                        if (booking.remainingAmount > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Sisa ${CurrencyFormatter.format(booking.remainingAmount)}',
                            style: AppTypography.labelBadge.copyWith(
                              color: AppColors.danger,
                              fontFeatures: AppTypography.tabularFeatures,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      StatusBadge(status: booking.paymentStatus),
                      const SizedBox(height: 6),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );

    const dashWidth = 6.0;
    const dashSpace = 4.0;
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
