import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/widgets/bento_card.dart';
import '../../core/widgets/status_badge.dart';
import '../../data/models/booking.dart';
import '../../data/models/court.dart';
import '../../providers/booking_provider.dart';
import '../../providers/database_provider.dart';
import '../schedule/widgets/booking_detail_sheet.dart';
import '../schedule/widgets/booking_form_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  bool _showUnpaidOnly = false;
  Timer? _minuteTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _minuteTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        if (mounted) {
          ref.read(currentTimeProvider.notifier).refresh();
        }
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(currentTimeProvider.notifier).refresh();
    }
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _quickMarkPaid(Booking booking) async {
    if (booking.id == null) return;
    await ref.read(bookingRepositoryProvider).markAsPaid(booking.id!);
    ref.read(dataVersionProvider.notifier).bump();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${booking.customerName} (${booking.receiptCode}) Lunas.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(homeDashboardProvider);
    final courtsAsync = ref.watch(courtsProvider);
    final courtMap = {
      for (final c in courtsAsync.value ?? const <Court>[]) c.id: c,
    };
    final now = ref.watch(currentTimeProvider);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async {
            ref.read(currentTimeProvider.notifier).refresh();
            ref.read(dataVersionProvider.notifier).bump();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            children: [
              _TopHeader(today: now),
              const SizedBox(height: 16),
              dashboardAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                ),
                error: (err, _) => BentoCard(
                  child: Text('Gagal memuat data: $err'),
                ),
                data: (data) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _HeroIncomeCard(
                      todayIncome: data.todayIncome,
                      monthIncome: data.monthIncome,
                      onTapSeeFinance: () =>
                          ref.read(selectedTabProvider.notifier).setTab(2),
                    ),
                    const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: BentoCard(
                              onTap: () {
                                ref
                                    .read(selectedDateProvider.notifier)
                                    .resetToday();
                                ref.read(selectedTabProvider.notifier).setTab(1);
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Lapangan',
                                          style:
                                              AppTypography.bodyCaption.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.sports_tennis_rounded,
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${data.occupiedCourtsCount}/${data.activeCourts.length} Terisi',
                                    style: AppTypography.headingScreen.copyWith(
                                      fontFeatures: AppTypography.tabularFeatures,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${AppDateFormatter.formatHour(data.openHour)} – ${AppDateFormatter.formatHour(data.closeHour)}',
                                    style: AppTypography.bodyCaption.copyWith(
                                      fontFeatures: AppTypography.tabularFeatures,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: BentoCard(
                              onTap: () {
                                setState(() => _showUnpaidOnly = true);
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Belum Lunas',
                                          style:
                                              AppTypography.bodyCaption.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.receipt_long_rounded,
                                        size: 16,
                                        color: data.unpaidBookings.isNotEmpty
                                            ? AppColors.dpText
                                            : AppColors.lunasText,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${data.unpaidBookings.length} Nota',
                                    style: AppTypography.headingScreen.copyWith(
                                      color: data.unpaidBookings.isNotEmpty
                                          ? AppColors.danger
                                          : AppColors.lunasText,
                                      fontFeatures: AppTypography.tabularFeatures,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    data.totalUnpaidRemaining > 0
                                        ? 'Sisa ${CurrencyFormatter.formatCompact(data.totalUnpaidRemaining)}'
                                        : 'Semua lunas',
                                    style: AppTypography.bodyCaption.copyWith(
                                      fontFeatures: AppTypography.tabularFeatures,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _CourtQuickStrip(
                      courts: data.activeCourts,
                      courtOccupancies: data.courtOccupancies,
                      onSelectCourt: (courtId) {
                        ref.read(selectedDateProvider.notifier).resetToday();
                        ref
                            .read(selectedCourtProvider.notifier)
                            .setCourt(courtId);
                        ref.read(selectedTabProvider.notifier).setTab(1);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _SegmentPill(
                                  label:
                                      'Hari Ini (${data.todayBookings.length})',
                                  selected: !_showUnpaidOnly,
                                  onTap: () =>
                                      setState(() => _showUnpaidOnly = false),
                                ),
                                const SizedBox(width: 8),
                                _SegmentPill(
                                  label:
                                      'Belum Lunas (${data.unpaidBookings.length})',
                                  selected: _showUnpaidOnly,
                                  onTap: () =>
                                      setState(() => _showUnpaidOnly = true),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        TextButton.icon(
                          onPressed: () => showBookingFormSheet(context),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Catat'),
                          style: TextButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _BookingListCard(
                      bookings: _showUnpaidOnly
                          ? data.unpaidBookings
                          : data.todayBookings,
                      courtMap: courtMap,
                      now: data.now,
                      emptyMessage: _showUnpaidOnly
                          ? 'Semua tagihan sudah lunas atau belum ada booking.'
                          : 'Belum ada booking hari ini.\nKetuk tombol + untuk mencatat booking pertama.',
                      onTapBooking: (b) => showBookingDetailSheet(context, b),
                      onQuickPay: _quickMarkPaid,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 96),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopHeader extends ConsumerWidget {
  const _TopHeader({required this.today});

  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            'assets/icon/shuttlo_icon.png',
            width: 44,
            height: 44,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Shuttlo', style: AppTypography.headingScreen),
              Text(
                AppDateFormatter.formatFullDay(today),
                style: AppTypography.bodyCaption,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => ref.read(selectedTabProvider.notifier).setTab(3),
          tooltip: 'Cadangkan & Lainnya',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.card,
            side: const BorderSide(color: AppColors.borderSubtle),
            minimumSize: const Size(48, 48),
          ),
          icon: const Icon(
            Icons.cloud_done_outlined,
            color: AppColors.primary,
            size: 20,
          ),
        ),
      ],
    );
  }
}

class _HeroIncomeCard extends StatelessWidget {
  const _HeroIncomeCard({
    required this.todayIncome,
    required this.monthIncome,
    required this.onTapSeeFinance,
  });

  final int todayIncome;
  final int monthIncome;
  final VoidCallback onTapSeeFinance;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: radius,
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(
                painter: _HeroWavePainter(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Uang Masuk Hari Ini',
                          style: AppTypography.bodyDefault.copyWith(
                            color: AppColors.onHeroSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Kas Offline',
                          style: AppTypography.labelBadge.copyWith(
                            color: AppColors.onHeroPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      CurrencyFormatter.format(todayIncome),
                      style: AppTypography.displayKpi,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Uang Masuk Bulan Ini',
                              style: AppTypography.bodyCaption.copyWith(
                                color: AppColors.onHeroSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                CurrencyFormatter.format(monthIncome),
                                style: AppTypography.headingCard.copyWith(
                                  color: AppColors.onHeroPrimary,
                                  fontFeatures: AppTypography.tabularFeatures,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Material(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          onTap: onTapSeeFinance,
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Text(
                              'Lihat Kas →',
                              style: AppTypography.bodyCaption.copyWith(
                                color: AppColors.onHeroPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroWavePainter extends CustomPainter {
  const _HeroWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final wave1Paint = Paint()
      ..color = const Color(0xFF3FA375).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final wave1 = Path()
      ..moveTo(-size.width * 0.05, size.height * 0.72)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.42,
        size.width * 0.62,
        size.height * 0.92,
        size.width * 1.05,
        size.height * 0.28,
      );
    canvas.drawPath(wave1, wave1Paint);

    final wave2Paint = Paint()
      ..color = const Color(0xFF228B5E).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final wave2 = Path()
      ..moveTo(size.width * 0.12, size.height * 1.04)
      ..cubicTo(
        size.width * 0.44,
        size.height * 0.56,
        size.width * 0.76,
        size.height * 0.78,
        size.width * 1.06,
        size.height * 0.52,
      );
    canvas.drawPath(wave2, wave2Paint);
  }

  @override
  bool shouldRepaint(covariant _HeroWavePainter oldDelegate) => false;
}

class _CourtQuickStrip extends StatelessWidget {
  const _CourtQuickStrip({
    required this.courts,
    required this.courtOccupancies,
    required this.onSelectCourt,
  });

  final List<Court> courts;
  final Map<int, CourtOccupancy> courtOccupancies;
  final ValueChanged<int> onSelectCourt;

  Widget _buildCourtTile(Court court) {
    final occupancy = courtOccupancies[court.id];
    final activeBooking = occupancy?.activeBooking;
    final nextBooking = occupancy?.nextBooking;
    final isOccupied = activeBooking != null;

    final String statusLabel = isOccupied ? 'Dipakai' : 'Kosong';
    final String? subtitle = isOccupied
        ? 's/d ${AppDateFormatter.formatHour(activeBooking.endHour)}'
        : (nextBooking != null
            ? 'Berikut: ${AppDateFormatter.formatHour(nextBooking.startHour)}'
            : null);

    return InkWell(
      onTap: () => onSelectCourt(court.id),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60, minWidth: 84),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isOccupied ? AppColors.primarySoft : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isOccupied
                ? AppColors.primaryActiveBorder
                : AppColors.borderSubtle,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                court.shortLabel,
                style: AppTypography.bodyCaption.copyWith(
                  color: isOccupied ? AppColors.primary : AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                statusLabel,
                style: AppTypography.labelBadge.copyWith(
                  color: isOccupied ? AppColors.lunasText : AppColors.textMuted,
                ),
                maxLines: 1,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  subtitle,
                  style: AppTypography.labelBadge.copyWith(
                    fontSize: 10,
                    height: 13 / 10,
                    fontWeight: FontWeight.w500,
                    color: isOccupied
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontFeatures: AppTypography.tabularFeatures,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (courts.isEmpty) return const SizedBox.shrink();
    if (courts.length <= 4) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: List.generate(courts.length, (index) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index < courts.length - 1 ? 8 : 0,
                ),
                child: _buildCourtTile(courts[index]),
              ),
            );
          }),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: List.generate(courts.length, (index) {
            return Padding(
              padding: EdgeInsets.only(
                right: index < courts.length - 1 ? 8 : 0,
              ),
              child: _buildCourtTile(courts[index]),
            );
          }),
        ),
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.bodyCaption.copyWith(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _BookingListCard extends StatelessWidget {
  const _BookingListCard({
    required this.bookings,
    required this.courtMap,
    required this.now,
    required this.emptyMessage,
    required this.onTapBooking,
    required this.onQuickPay,
  });

  final List<Booking> bookings;
  final Map<int, Court> courtMap;
  final DateTime now;
  final String emptyMessage;
  final ValueChanged<Booking> onTapBooking;
  final ValueChanged<Booking> onQuickPay;

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return BentoCard(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Center(
          child: Column(
            children: [
              const Icon(
                Icons.event_available_rounded,
                size: 32,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 8),
              Text(
                emptyMessage,
                style: AppTypography.bodySecondary,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return BentoCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < bookings.length; index++) ...[
            if (index > 0) const Divider(indent: 16, endIndent: 16),
            Builder(
              builder: (context) {
                final b = bookings[index];
                final initials = _initials(b.customerName);
                final timeRange =
                    '${AppDateFormatter.formatHour(b.startHour)}–${AppDateFormatter.formatHour(b.endHour)}';
                final compactDate = AppDateFormatter.formatCompactDate(
                  AppDateFormatter.parseDateKey(b.date),
                );
                final courtLabel =
                    courtMap[b.courtId]?.shortLabel ?? 'Lap ${b.courtId}';
                final timeStatus = b.timeStatusAt(now);

                return InkWell(
                  onTap: () => onTapBooking(b),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: AppColors.primarySoft,
                          child: Text(
                            initials,
                            style: AppTypography.bodyDefault.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.customerName,
                                style: AppTypography.headingCard,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '$courtLabel · $timeRange · $compactDate',
                                    style: AppTypography.bodyCaption.copyWith(
                                      fontFeatures:
                                          AppTypography.tabularFeatures,
                                    ),
                                  ),
                                  if (timeStatus == BookingTimeStatus.active)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.lunasBg,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: const BoxDecoration(
                                              color: AppColors.primary,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Main',
                                            style: AppTypography.labelBadge
                                                .copyWith(
                                              fontSize: 10,
                                              height: 12 / 10,
                                              color: AppColors.lunasText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else if (timeStatus ==
                                      BookingTimeStatus.completed)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.slotEmpty,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: AppColors.borderSubtle,
                                        ),
                                      ),
                                      child: Text(
                                        'Selesai',
                                        style: AppTypography.labelBadge
                                            .copyWith(
                                          fontSize: 10,
                                          height: 12 / 10,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (b.remainingAmount > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Sisa ${CurrencyFormatter.format(b.remainingAmount)}',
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
                            StatusBadge(status: b.paymentStatus),
                            if (!b.isPaidOff) ...[
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () => onQuickPay(b),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: AppColors.primaryActiveBorder,
                                    ),
                                  ),
                                  child: Text(
                                    'Tandai Lunas',
                                    style: AppTypography.labelBadge.copyWith(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}
