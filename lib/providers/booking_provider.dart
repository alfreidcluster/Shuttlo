import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/date_formatter.dart';
import '../data/models/booking.dart';
import '../data/models/court.dart';
import 'database_provider.dart';

/// Injectable clock source so real-time occupancy logic and widgets
/// can be verified deterministically in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

class CurrentTimeNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(clockProvider)();

  void refresh() {
    state = ref.read(clockProvider)();
  }
}

final currentTimeProvider = NotifierProvider<CurrentTimeNotifier, DateTime>(
  CurrentTimeNotifier.new,
);

/// Emits a new `YYYY-MM-DD` key only when the calendar day rolls over,
/// avoiding redundant SQLite queries on every 1-minute clock tick.
final currentDateKeyProvider = Provider<String>((ref) {
  final now = ref.watch(currentTimeProvider);
  return AppDateFormatter.toDateKey(now);
});

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.read(clockProvider)();
    return DateTime(now.year, now.month, now.day);
  }

  void setDate(DateTime date) {
    state = DateTime(date.year, date.month, date.day);
  }

  void shiftDays(int delta) {
    state = state.add(Duration(days: delta));
  }

  void resetToday() {
    final now = ref.read(clockProvider)();
    state = DateTime(now.year, now.month, now.day);
  }
}

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(
  SelectedDateNotifier.new,
);

class SelectedCourtNotifier extends Notifier<int> {
  @override
  int build() => 1;

  void setCourt(int courtId) => state = courtId;
}

final selectedCourtProvider = NotifierProvider<SelectedCourtNotifier, int>(
  SelectedCourtNotifier.new,
);

class CourtOccupancy {
  const CourtOccupancy({
    required this.court,
    this.activeBooking,
    this.nextBooking,
  });

  final Court court;
  final Booking? activeBooking;
  final Booking? nextBooking;

  bool get isOccupied => activeBooking != null;
}

class CourtOccupancySummary {
  const CourtOccupancySummary({
    required this.occupiedCourtsCount,
    required this.courtOccupancies,
  });

  final int occupiedCourtsCount;
  final Map<int, CourtOccupancy> courtOccupancies;

  /// Computes real-time court occupancy at [now].
  ///
  /// A court is occupied only if an active (non-cancelled) booking satisfies
  /// `now >= startDateTime && now < endDateTime`. When free, [nextBooking]
  /// captures the earliest upcoming booking later on [now]'s date, if any.
  static CourtOccupancySummary compute({
    required List<Court> activeCourts,
    required List<Booking> bookings,
    required DateTime now,
  }) {
    final todayKey = AppDateFormatter.toDateKey(now);
    final occupancies = <int, CourtOccupancy>{};
    var occupiedCount = 0;

    for (final court in activeCourts) {
      Booking? activeBooking;
      Booking? nextBooking;

      for (final b in bookings) {
        if (b.isCancelled || b.courtId != court.id) continue;
        if (b.isActiveAt(now)) {
          activeBooking ??= b;
        } else if (b.date == todayKey && b.isUpcomingAt(now)) {
          if (nextBooking == null || b.startHour < nextBooking.startHour) {
            nextBooking = b;
          }
        }
      }

      if (activeBooking != null) {
        occupiedCount++;
      }

      occupancies[court.id] = CourtOccupancy(
        court: court,
        activeBooking: activeBooking,
        nextBooking: nextBooking,
      );
    }

    return CourtOccupancySummary(
      occupiedCourtsCount: occupiedCount,
      courtOccupancies: occupancies,
    );
  }
}

class HomeDashboardData {
  const HomeDashboardData({
    required this.todayIncome,
    required this.monthIncome,
    required this.occupiedCourtsCount,
    required this.activeCourts,
    required this.courtOccupancies,
    required this.todayBookings,
    required this.unpaidBookings,
    required this.totalUnpaidRemaining,
    required this.openHour,
    required this.closeHour,
    required this.now,
  });

  final int todayIncome;
  final int monthIncome;
  final int occupiedCourtsCount;
  final List<Court> activeCourts;
  final Map<int, CourtOccupancy> courtOccupancies;
  final List<Booking> todayBookings;
  final List<Booking> unpaidBookings;
  final int totalUnpaidRemaining;
  final int openHour;
  final int closeHour;
  final DateTime now;
}

class _HomeDashboardRaw {
  const _HomeDashboardRaw({
    required this.todayIncome,
    required this.monthIncome,
    required this.activeCourts,
    required this.todayBookings,
    required this.unpaidBookings,
    required this.totalUnpaidRemaining,
    required this.openHour,
    required this.closeHour,
  });

  final int todayIncome;
  final int monthIncome;
  final List<Court> activeCourts;
  final List<Booking> todayBookings;
  final List<Booking> unpaidBookings;
  final int totalUnpaidRemaining;
  final int openHour;
  final int closeHour;
}

final _homeDashboardRawProvider =
    FutureProvider<_HomeDashboardRaw>((ref) async {
  ref.watch(dataVersionProvider);
  final todayKey = ref.watch(currentDateKeyProvider);
  final repo = ref.watch(bookingRepositoryProvider);
  final db = ref.watch(appDatabaseProvider);
  final todayDate = AppDateFormatter.parseDateKey(todayKey);
  final monthKey = AppDateFormatter.toMonthKey(todayDate);

  final results = await Future.wait([
    repo.getIncomeForDate(todayKey),
    repo.getIncomeForMonth(monthKey),
    repo.getBookingsForDate(todayKey),
    repo.getUnpaidBookings(),
    db.getCourts(activeOnly: true),
    db.getOperatingHours(),
  ]);

  final todayIncome = results[0] as int;
  final monthIncome = results[1] as int;
  final todayBookings = results[2] as List<Booking>;
  final unpaidBookings = results[3] as List<Booking>;
  final activeCourts = results[4] as List<Court>;
  final hours = results[5] as ({int openHour, int closeHour});
  final totalUnpaidRemaining = unpaidBookings.fold<int>(
    0,
    (sum, b) => sum + b.remainingAmount,
  );

  return _HomeDashboardRaw(
    todayIncome: todayIncome,
    monthIncome: monthIncome,
    activeCourts: activeCourts,
    todayBookings: todayBookings,
    unpaidBookings: unpaidBookings,
    totalUnpaidRemaining: totalUnpaidRemaining,
    openHour: hours.openHour,
    closeHour: hours.closeHour,
  );
});

final homeDashboardProvider = Provider<AsyncValue<HomeDashboardData>>((ref) {
  final rawAsync = ref.watch(_homeDashboardRawProvider);
  final now = ref.watch(currentTimeProvider);
  return rawAsync.whenData((raw) {
    final summary = CourtOccupancySummary.compute(
      activeCourts: raw.activeCourts,
      bookings: raw.todayBookings,
      now: now,
    );
    return HomeDashboardData(
      todayIncome: raw.todayIncome,
      monthIncome: raw.monthIncome,
      occupiedCourtsCount: summary.occupiedCourtsCount,
      activeCourts: raw.activeCourts,
      courtOccupancies: summary.courtOccupancies,
      todayBookings: raw.todayBookings,
      unpaidBookings: raw.unpaidBookings,
      totalUnpaidRemaining: raw.totalUnpaidRemaining,
      openHour: raw.openHour,
      closeHour: raw.closeHour,
      now: now,
    );
  });
});

final scheduleBookingsProvider = FutureProvider<List<Booking>>((ref) async {
  ref.watch(dataVersionProvider);
  final date = ref.watch(selectedDateProvider);
  final selectedCourtId = ref.watch(selectedCourtProvider);
  final activeCourts = await ref.watch(activeCourtsProvider.future);
  final effectiveCourtId = activeCourts.isEmpty
      ? selectedCourtId
      : (activeCourts.any((c) => c.id == selectedCourtId)
          ? selectedCourtId
          : activeCourts.first.id);
  final repo = ref.watch(bookingRepositoryProvider);
  return repo.getBookingsForDateAndCourt(
    AppDateFormatter.toDateKey(date),
    effectiveCourtId,
  );
});
