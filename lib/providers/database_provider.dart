import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/app_database.dart';
import '../data/models/court.dart';
import '../data/repositories/backup_repository.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/customer_repository.dart';
import '../data/repositories/expense_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});

final bookingRepositoryProvider = Provider<BookingRepository>((ref) {
  return BookingRepository(ref.watch(appDatabaseProvider));
});

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  return CustomerRepository(ref.watch(appDatabaseProvider));
});

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return ExpenseRepository(ref.watch(appDatabaseProvider));
});

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(ref.watch(appDatabaseProvider));
});

class DataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

class SelectedTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) => state = index;
}

final selectedTabProvider = NotifierProvider<SelectedTabNotifier, int>(
  SelectedTabNotifier.new,
);

class DefaultHourlyRateNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    ref.watch(dataVersionProvider);
    return ref.watch(appDatabaseProvider).getDefaultHourlyRate();
  }

  Future<void> updateRate(int newRate) async {
    await ref.read(appDatabaseProvider).setDefaultHourlyRate(newRate);
    ref.read(dataVersionProvider.notifier).bump();
  }
}

final defaultHourlyRateProvider =
    AsyncNotifierProvider<DefaultHourlyRateNotifier, int>(
  DefaultHourlyRateNotifier.new,
);

class HallProfileNotifier
    extends AsyncNotifier<({String hallName, String paymentInfo})> {
  @override
  Future<({String hallName, String paymentInfo})> build() async {
    ref.watch(dataVersionProvider);
    return ref.watch(appDatabaseProvider).getHallProfile();
  }

  Future<void> updateProfile({
    required String hallName,
    required String paymentInfo,
  }) async {
    await ref.read(appDatabaseProvider).setHallProfile(
          hallName: hallName,
          paymentInfo: paymentInfo,
        );
    ref.read(dataVersionProvider.notifier).bump();
  }
}

final hallProfileProvider = AsyncNotifierProvider<HallProfileNotifier,
    ({String hallName, String paymentInfo})>(
  HallProfileNotifier.new,
);

class OperatingHoursNotifier
    extends AsyncNotifier<({int openHour, int closeHour})> {
  @override
  Future<({int openHour, int closeHour})> build() async {
    ref.watch(dataVersionProvider);
    return ref.watch(appDatabaseProvider).getOperatingHours();
  }

  Future<void> updateHours({
    required int openHour,
    required int closeHour,
  }) async {
    await ref.read(appDatabaseProvider).setOperatingHours(
          openHour: openHour,
          closeHour: closeHour,
        );
    ref.read(dataVersionProvider.notifier).bump();
  }
}

final operatingHoursProvider = AsyncNotifierProvider<OperatingHoursNotifier,
    ({int openHour, int closeHour})>(
  OperatingHoursNotifier.new,
);

final courtsProvider = FutureProvider<List<Court>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(appDatabaseProvider).getCourts();
});

final activeCourtsProvider = FutureProvider<List<Court>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(appDatabaseProvider).getCourts(activeOnly: true);
});

final courtBookingCountsProvider = FutureProvider<Map<int, int>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(appDatabaseProvider).getBookingCountsByCourt();
});
