import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shuttlo/app.dart';
import 'package:shuttlo/core/utils/phone_formatter.dart';
import 'package:shuttlo/core/widgets/bento_card.dart';
import 'package:shuttlo/core/widgets/primary_pill_button.dart';
import 'package:shuttlo/core/widgets/status_badge.dart';
import 'package:shuttlo/data/database/app_database.dart';
import 'package:shuttlo/data/models/booking.dart';
import 'package:shuttlo/data/models/court.dart';
import 'package:shuttlo/data/models/customer.dart';
import 'package:shuttlo/data/models/expense.dart';
import 'package:shuttlo/data/repositories/backup_repository.dart';
import 'package:shuttlo/data/repositories/booking_repository.dart';
import 'package:shuttlo/data/repositories/customer_repository.dart';
import 'package:shuttlo/data/repositories/expense_repository.dart';
import 'package:shuttlo/features/schedule/widgets/booking_form_sheet.dart';
import 'package:shuttlo/providers/booking_provider.dart';
import 'package:shuttlo/providers/database_provider.dart';
import 'package:sqflite/sqflite.dart';

class _InMemoryStore {
  final List<Court> courts = [
    const Court(id: 1, name: 'Lapangan 1', sortOrder: 1),
    const Court(id: 2, name: 'Lapangan 2', sortOrder: 2),
  ];
  final List<Booking> bookings = [];
  final List<Customer> customers = [];
  final List<Expense> expenses = [];
  int defaultRate = 80000;
  String hallName = AppDatabase.defaultHallName;
  String paymentInfo = '';
  int openHour = AppDatabase.defaultOpenHour;
  int closeHour = AppDatabase.defaultCloseHour;
  int _nextCourtId = 3;
  int _nextBookingId = 1;
  int _nextCustomerId = 1;
  int _nextExpenseId = 1;
}

class _FakeAppDatabase implements AppDatabase {
  _FakeAppDatabase(this.store);

  final _InMemoryStore store;

  @override
  Future<void> clearAllBusinessData() async {
    store.bookings.clear();
    store.customers.clear();
    store.expenses.clear();
  }

  @override
  Future<Database> get database => throw UnimplementedError();

  @override
  Future<List<Court>> getCourts({bool activeOnly = false}) async {
    final list = store.courts
        .where((c) => !activeOnly || c.isActive)
        .toList()
      ..sort((a, b) {
        final orderCmp = a.sortOrder.compareTo(b.sortOrder);
        return orderCmp != 0 ? orderCmp : a.id.compareTo(b.id);
      });
    return list;
  }

  @override
  Future<Map<int, int>> getBookingCountsByCourt() async {
    final counts = <int, int>{};
    for (final b in store.bookings) {
      counts[b.courtId] = (counts[b.courtId] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Future<Court> addCourt({required String name, int? hourlyRate}) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Nama lapangan wajib diisi.');
    final nextOrder = store.courts.isEmpty
        ? 1
        : store.courts
                .map((c) => c.sortOrder)
                .reduce((a, b) => a > b ? a : b) +
            1;
    final court = Court(
      id: store._nextCourtId++,
      name: cleanName,
      hourlyRate: hourlyRate,
      isActive: true,
      sortOrder: nextOrder,
    );
    store.courts.add(court);
    return court;
  }

  @override
  Future<void> updateCourt({
    required int id,
    required String name,
    int? hourlyRate,
  }) async {
    final idx = store.courts.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    store.courts[idx] = store.courts[idx].copyWith(
      name: name.trim(),
      hourlyRate: hourlyRate,
      clearHourlyRate: hourlyRate == null,
    );
  }

  @override
  Future<void> setCourtActive({
    required int id,
    required bool isActive,
  }) async {
    final idx = store.courts.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    final target = store.courts[idx];
    if (!isActive && target.isActive) {
      final activeCount = store.courts.where((c) => c.isActive).length;
      if (activeCount <= 1) {
        throw StateError('Minimal harus ada 1 lapangan aktif.');
      }
    }
    store.courts[idx] = target.copyWith(isActive: isActive);
  }

  @override
  Future<void> deleteCourt(int id) async {
    final idx = store.courts.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    final target = store.courts[idx];
    if (target.isActive && store.courts.where((c) => c.isActive).length <= 1) {
      throw StateError('Minimal harus ada 1 lapangan aktif.');
    }
    if (store.bookings.any((b) => b.courtId == id)) {
      throw StateError(
        'Lapangan dengan riwayat booking tidak bisa dihapus permanen. Nonaktifkan saja.',
      );
    }
    store.courts.removeAt(idx);
  }

  @override
  Future<({int openHour, int closeHour})> getOperatingHours() async => (
        openHour: store.openHour,
        closeHour: store.closeHour,
      );

  @override
  Future<void> setOperatingHours({
    required int openHour,
    required int closeHour,
  }) async {
    if (closeHour <= openHour) {
      throw ArgumentError('Jam tutup harus lebih besar dari jam buka.');
    }
    store.openHour = openHour;
    store.closeHour = closeHour;
  }

  @override
  Future<int> getDefaultHourlyRate() async => store.defaultRate;

  @override
  Future<void> setDefaultHourlyRate(int rate) async {
    store.defaultRate = rate;
  }

  @override
  Future<({String hallName, String paymentInfo})> getHallProfile() async => (
        hallName: store.hallName,
        paymentInfo: store.paymentInfo,
      );

  @override
  Future<void> setHallProfile({
    required String hallName,
    required String paymentInfo,
  }) async {
    store.hallName = hallName.trim().isEmpty
        ? AppDatabase.defaultHallName
        : hallName.trim();
    store.paymentInfo = paymentInfo.trim();
  }
}

class _FakeBookingRepository implements BookingRepository {
  _FakeBookingRepository(this.store);

  final _InMemoryStore store;

  @override
  Future<Booking?> checkConflict({
    required String date,
    required int courtId,
    required int startHour,
    required int duration,
    int? excludeBookingId,
  }) async {
    return Booking.findConflict(
      existingBookings: store.bookings,
      date: date,
      courtId: courtId,
      startHour: startHour,
      duration: duration,
      excludeBookingId: excludeBookingId,
    );
  }

  @override
  Future<Booking> createBooking({
    required String customerName,
    required String customerPhone,
    required String date,
    required int courtId,
    required int startHour,
    required int duration,
    required int hourlyRate,
    required int dpAmount,
    String? notes,
  }) async {
    final conflict = await checkConflict(
      date: date,
      courtId: courtId,
      startHour: startHour,
      duration: duration,
    );
    if (conflict != null) {
      final courtName = store.courts
          .firstWhere(
            (c) => c.id == courtId,
            orElse: () => Court(
              id: courtId,
              name: 'Lapangan $courtId',
              sortOrder: courtId,
            ),
          )
          .name;
      throw BookingConflictException(
        'Jadwal bentrok! $courtName sudah dipesan oleh ${conflict.customerName}.',
        conflict,
      );
    }

    final normalizedPhone = PhoneFormatter.normalize(customerPhone);
    final nowIso = DateTime.now().toIso8601String();
    var customerIdx =
        store.customers.indexWhere((c) => c.phone == normalizedPhone);
    int customerId;
    if (customerIdx >= 0) {
      final existing = store.customers[customerIdx];
      customerId = existing.id!;
      store.customers[customerIdx] = existing.copyWith(
        name: customerName.trim(),
        updatedAt: nowIso,
      );
    } else {
      customerId = store._nextCustomerId++;
      store.customers.add(
        Customer(
          id: customerId,
          name: customerName.trim(),
          phone: normalizedPhone,
          createdAt: nowIso,
          updatedAt: nowIso,
        ),
      );
    }

    final total = Booking.calculateTotal(
      duration: duration,
      hourlyRate: hourlyRate,
    );
    final remaining = Booking.calculateRemaining(
      totalAmount: total,
      dpAmount: dpAmount,
    );
    final status = Booking.derivePaymentStatus(
      totalAmount: total,
      dpAmount: dpAmount,
    );
    final id = store._nextBookingId++;
    final booking = Booking(
      id: id,
      receiptCode: '#SH-${1000 + id}',
      courtId: courtId,
      customerId: customerId,
      customerName: customerName.trim(),
      customerPhone: normalizedPhone,
      date: date,
      startHour: startHour,
      duration: duration,
      endHour: startHour + duration,
      hourlyRate: hourlyRate,
      totalAmount: total,
      dpAmount: dpAmount,
      remainingAmount: remaining,
      paymentStatus: status,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    store.bookings.add(booking);
    return booking;
  }

  @override
  Future<Booking> updateBooking({
    required Booking existing,
    required String customerName,
    required String customerPhone,
    required String date,
    required int courtId,
    required int startHour,
    required int duration,
    required int hourlyRate,
    required int dpAmount,
    String? notes,
  }) async {
    final conflict = await checkConflict(
      date: date,
      courtId: courtId,
      startHour: startHour,
      duration: duration,
      excludeBookingId: existing.id,
    );
    if (conflict != null) {
      final courtName = store.courts
          .firstWhere(
            (c) => c.id == courtId,
            orElse: () => Court(
              id: courtId,
              name: 'Lapangan $courtId',
              sortOrder: courtId,
            ),
          )
          .name;
      throw BookingConflictException(
        'Jadwal bentrok! $courtName sudah dipesan oleh ${conflict.customerName}.',
        conflict,
      );
    }
    final total = Booking.calculateTotal(
      duration: duration,
      hourlyRate: hourlyRate,
    );
    final remaining = Booking.calculateRemaining(
      totalAmount: total,
      dpAmount: dpAmount,
    );
    final status = Booking.derivePaymentStatus(
      totalAmount: total,
      dpAmount: dpAmount,
    );
    final updated = existing.copyWith(
      customerName: customerName.trim(),
      customerPhone: PhoneFormatter.normalize(customerPhone),
      date: date,
      courtId: courtId,
      startHour: startHour,
      duration: duration,
      endHour: startHour + duration,
      hourlyRate: hourlyRate,
      totalAmount: total,
      dpAmount: dpAmount,
      remainingAmount: remaining,
      paymentStatus: status,
      notes: notes,
      updatedAt: DateTime.now().toIso8601String(),
    );
    final idx = store.bookings.indexWhere((b) => b.id == existing.id);
    if (idx >= 0) store.bookings[idx] = updated;
    return updated;
  }

  @override
  Future<Booking> markAsPaid(int bookingId) async {
    final idx = store.bookings.indexWhere((b) => b.id == bookingId);
    final current = store.bookings[idx];
    final updated = current.copyWith(
      dpAmount: current.totalAmount,
      remainingAmount: 0,
      paymentStatus: PaymentStatus.lunas,
      updatedAt: DateTime.now().toIso8601String(),
    );
    store.bookings[idx] = updated;
    return updated;
  }

  @override
  Future<Booking> addPayment(int bookingId, int addedAmount) async {
    final idx = store.bookings.indexWhere((b) => b.id == bookingId);
    final current = store.bookings[idx];
    final nextDp = (current.dpAmount + addedAmount).clamp(0, current.totalAmount);
    final updated = current.copyWith(
      dpAmount: nextDp,
      remainingAmount: Booking.calculateRemaining(
        totalAmount: current.totalAmount,
        dpAmount: nextDp,
      ),
      paymentStatus: Booking.derivePaymentStatus(
        totalAmount: current.totalAmount,
        dpAmount: nextDp,
      ),
    );
    store.bookings[idx] = updated;
    return updated;
  }

  @override
  Future<void> cancelBooking(int bookingId) async {
    final idx = store.bookings.indexWhere((b) => b.id == bookingId);
    if (idx >= 0) {
      store.bookings[idx] = store.bookings[idx].copyWith(status: 'cancelled');
    }
  }

  @override
  Future<List<Booking>> getBookingsForDate(String dateKey) async => store.bookings
      .where((b) => !b.isCancelled && b.date == dateKey)
      .toList();

  @override
  Future<List<Booking>> getBookingsForDateAndCourt(
    String dateKey,
    int courtId,
  ) async =>
      store.bookings
          .where((b) => !b.isCancelled && b.date == dateKey && b.courtId == courtId)
          .toList();

  @override
  Future<List<Booking>> getUnpaidBookings() async => store.bookings
      .where((b) => !b.isCancelled && !b.isPaidOff)
      .toList();

  @override
  Future<int> getIncomeForDate(String dateKey) async => store.bookings
      .where((b) => !b.isCancelled && b.date == dateKey)
      .fold<int>(0, (sum, b) => sum + b.dpAmount);

  @override
  Future<int> getIncomeForMonth(String monthKey) async => store.bookings
      .where((b) => !b.isCancelled && b.date.startsWith(monthKey))
      .fold<int>(0, (sum, b) => sum + b.dpAmount);

  @override
  Future<Map<String, int>> getDailyIncomeSeries(
    DateTime endDate,
    int days,
  ) async {
    final map = <String, int>{};
    for (final b in store.bookings.where((b) => !b.isCancelled)) {
      map[b.date] = (map[b.date] ?? 0) + b.dpAmount;
    }
    return map;
  }
}

class _FakeCustomerRepository implements CustomerRepository {
  _FakeCustomerRepository(this.store);

  final _InMemoryStore store;

  @override
  Future<void> deleteCustomer(int id) async {
    store.customers.removeWhere((c) => c.id == id);
  }

  @override
  Future<List<Customer>> getCustomers({String query = ''}) async {
    final q = query.trim().toLowerCase();
    return store.customers
        .where(
          (c) =>
              q.isEmpty ||
              c.name.toLowerCase().contains(q) ||
              c.phone.contains(q),
        )
        .map((c) {
          final count = store.bookings
              .where((b) => !b.isCancelled && b.customerPhone == c.phone)
              .length;
          return c.copyWith(bookingCount: count);
        })
        .toList();
  }

  @override
  Future<Customer> upsertCustomer({
    int? id,
    required String name,
    required String phone,
    String? notes,
  }) async {
    final normalized = PhoneFormatter.normalize(phone);
    final trimmedNotes = notes?.trim().isEmpty == true ? null : notes?.trim();
    final nowIso = DateTime.now().toIso8601String();
    if (id != null) {
      final hasConflict = store.customers.any(
        (c) => c.id != id && c.phone == normalized,
      );
      if (hasConflict) {
        throw StateError('Nomor WhatsApp sudah terdaftar pada pelanggan lain.');
      }
      final idx = store.customers.indexWhere((c) => c.id == id);
      final updated = Customer(
        id: id,
        name: name.trim(),
        phone: normalized,
        notes: trimmedNotes,
        createdAt: idx >= 0 ? store.customers[idx].createdAt : nowIso,
        updatedAt: nowIso,
      );
      if (idx >= 0) store.customers[idx] = updated;
      return updated;
    }

    final existingIdx =
        store.customers.indexWhere((c) => c.phone == normalized);
    if (existingIdx >= 0) {
      final existing = store.customers[existingIdx];
      final updated = existing.copyWith(
        name: name.trim(),
        notes: trimmedNotes ?? existing.notes,
        updatedAt: nowIso,
      );
      store.customers[existingIdx] = updated;
      return updated;
    }

    final customer = Customer(
      id: store._nextCustomerId++,
      name: name.trim(),
      phone: normalized,
      notes: trimmedNotes,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    store.customers.add(customer);
    return customer;
  }
}

class _FakeExpenseRepository implements ExpenseRepository {
  _FakeExpenseRepository(this.store);

  final _InMemoryStore store;

  @override
  Future<Expense> addExpense({
    required String category,
    required int amount,
    required String date,
    required String description,
  }) async {
    final expense = Expense(
      id: store._nextExpenseId++,
      category: category,
      amount: amount,
      date: date,
      description: description.trim(),
      createdAt: DateTime.now().toIso8601String(),
    );
    store.expenses.add(expense);
    return expense;
  }

  @override
  Future<void> deleteExpense(int id) async {
    store.expenses.removeWhere((e) => e.id == id);
  }

  @override
  Future<Map<String, int>> getDailyExpenseSeries(
    DateTime endDate,
    int days,
  ) async {
    final map = <String, int>{};
    for (final e in store.expenses) {
      map[e.date] = (map[e.date] ?? 0) + e.amount;
    }
    return map;
  }

  @override
  Future<List<Expense>> getExpensesForMonth(String monthKey) async =>
      store.expenses.where((e) => e.date.startsWith(monthKey)).toList();

  @override
  Future<int> getTotalExpenseForMonth(String monthKey) async => store.expenses
      .where((e) => e.date.startsWith(monthKey))
      .fold<int>(0, (sum, e) => sum + e.amount);
}

class _FakeBackupRepository implements BackupRepository {
  _FakeBackupRepository(this.store);

  final _InMemoryStore store;

  @override
  Map<String, dynamic> buildBackupPayload({
    required List<Map<String, dynamic>> courts,
    required List<Map<String, dynamic>> customers,
    required List<Map<String, dynamic>> bookings,
    required List<Map<String, dynamic>> expenses,
    List<Map<String, dynamic>> settings = const [],
    DateTime? exportedAt,
  }) =>
      BackupRepository(AppDatabase.instance).buildBackupPayload(
        courts: courts,
        customers: customers,
        bookings: bookings,
        expenses: expenses,
        settings: settings,
        exportedAt: exportedAt,
      );

  @override
  String buildBackupFileName([DateTime? now]) =>
      BackupRepository(AppDatabase.instance).buildBackupFileName(now);

  @override
  String encodeBackupJson(Map<String, dynamic> payload) =>
      jsonEncode(payload);

  @override
  Future<({String fileName, String jsonString})> exportBackupJson() async => (
        fileName: buildBackupFileName(),
        jsonString: encodeBackupJson(
          buildBackupPayload(
            courts: const [],
            customers: store.customers.map((c) => c.toMap()).toList(),
            bookings: store.bookings.map((b) => b.toMap()).toList(),
            expenses: store.expenses.map((e) => e.toMap()).toList(),
          ),
        ),
      );

  @override
  Future<void> restoreFromBackup(Map<String, dynamic> data) async {}

  @override
  Map<String, dynamic> validateBackupJson(String rawJson) =>
      BackupRepository(AppDatabase.instance).validateBackupJson(rawJson);
}

Future<void> _runFullAppFlow(
  WidgetTester tester,
  Size viewportSize,
) async {
  final store = _InMemoryStore();
  final overflowErrors = <FlutterErrorDetails>[];
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.toString().contains('overflowed') ||
        details.toString().contains('RenderFlex')) {
      overflowErrors.add(details);
    }
    originalOnError?.call(details);
  };

  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    FlutterError.onError = originalOnError;
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(_FakeAppDatabase(store)),
        bookingRepositoryProvider
            .overrideWithValue(_FakeBookingRepository(store)),
        customerRepositoryProvider
            .overrideWithValue(_FakeCustomerRepository(store)),
        expenseRepositoryProvider
            .overrideWithValue(_FakeExpenseRepository(store)),
        backupRepositoryProvider
            .overrideWithValue(_FakeBackupRepository(store)),
      ],
      child: const ShuttloApp(),
    ),
  );
  await tester.pumpAndSettle();

  // 0. Verify clean 2-court initial empty state on Beranda
  expect(find.text('Rp 0'), findsWidgets);
  expect(find.text('0/2 Terisi'), findsOneWidget);
  expect(find.text('07:00 – 22:00'), findsOneWidget);
  expect(find.text('0 Nota'), findsOneWidget);
  expect(find.text('Lap 1'), findsOneWidget);
  expect(find.text('Lap 2'), findsOneWidget);
  expect(find.text('Lap 3'), findsNothing);
  expect(find.text('Lap 4'), findsNothing);
  expect(find.textContaining('Belum ada booking hari ini.'), findsOneWidget);

  final courtCardSize = tester.getSize(
    find.ancestor(of: find.text('Lapangan'), matching: find.byType(BentoCard)),
  );
  final unpaidCardSize = tester.getSize(
    find.ancestor(
      of: find.text('Belum Lunas').first,
      matching: find.byType(BentoCard),
    ),
  );
  expect(courtCardSize.height, equals(unpaidCardSize.height));

  // 1. Tap floating '+ Booking' pill to open Booking Baru sheet
  expect(find.text('Booking'), findsOneWidget);
  await tester.tap(find.byTooltip('Booking Baru'));
  await tester.pumpAndSettle();

  expect(find.text('Booking Baru'), findsOneWidget);

  // Fill customer name & phone
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama Pemesan *'),
    'Raka Wijaya',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
    '081299887766',
  );

  // Select Lap 2 and DP 50% (Rp 80.000 out of Rp 160.000)
  await tester.tap(
    find.descendant(
      of: find.byType(BookingFormSheet),
      matching: find.text('Lap 2'),
    ),
  );
  await tester.pumpAndSettle();

  final dp50Chip = find.text('DP 50%');
  await tester.ensureVisible(dp50Chip);
  await tester.tap(dp50Chip);
  await tester.pumpAndSettle();

  final saveBtn = find.text('Simpan Booking');
  await tester.ensureVisible(saveBtn);
  await tester.tap(saveBtn);
  await tester.pumpAndSettle();

  // 2. Verify 2 default court pills fit without scrolling and booking appears in Jadwal (Lap 2)
  await tester.tap(find.text('Jadwal'));
  await tester.pumpAndSettle();

  expect(find.text('Lap 1'), findsOneWidget);
  expect(find.text('Lap 2'), findsOneWidget);
  expect(
    tester.getTopRight(find.text('Lap 2')).dx,
    lessThanOrEqualTo(viewportSize.width),
  );

  await tester.tap(find.text('Lap 2'));
  await tester.pumpAndSettle();

  // Scroll the hourly timeline so 18:00 - 20:00 is clearly above the BottomAppBar
  final scheduleTimeline = find.byType(Scrollable).last;
  await tester.scrollUntilVisible(
    find.text('Raka Wijaya'),
    250,
    scrollable: scheduleTimeline,
  );
  await tester.drag(scheduleTimeline, const Offset(0, -150));
  await tester.pumpAndSettle();

  expect(find.text('Raka Wijaya'), findsOneWidget);
  expect(find.textContaining('18:00 - 20:00'), findsOneWidget);

  // 3. Try to book the same overlapping slot -> assert Indonesian conflict error appears
  await tester.tap(find.byTooltip('Booking Baru'));
  await tester.pumpAndSettle();

  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama Pemesan *'),
    'Dewi Kartika',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
    '081355443322',
  );
  await tester.tap(
    find.descendant(
      of: find.byType(BookingFormSheet),
      matching: find.text('Lap 2'),
    ),
  );
  await tester.pumpAndSettle();

  expect(
    find.textContaining('Jadwal bentrok dengan Raka Wijaya'),
    findsOneWidget,
  );

  // Close conflict form
  await tester.tap(find.byTooltip('Tutup'));
  await tester.pumpAndSettle();

  // 4. Open Raka Wijaya booking detail -> mark as Lunas -> verify Beranda updates
  await tester.tap(find.text('Raka Wijaya'));
  await tester.pumpAndSettle();

  expect(find.text('Nota & Bayar'), findsOneWidget);
  await tester.tap(find.text('Tandai Lunas'));
  await tester.pumpAndSettle();

  await tester.tap(find.byTooltip('Tutup'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Beranda'));
  await tester.pumpAndSettle();

  // Full 2-hour booking at Rp 80.000/hr = Rp 160.000 & compact single-line subtitle
  expect(find.text('Rp 160.000'), findsWidgets);
  expect(find.textContaining('Lap 2 · 18:00–20:00 · '), findsOneWidget);

  // 5. Tap "Lihat Kas →" on Beranda hero card -> verify switch to Kas, FAB hidden, chart legend & hero width
  expect(find.text('Lihat Kas →'), findsOneWidget);
  await tester.tap(find.text('Lihat Kas →'));
  await tester.pumpAndSettle();

  expect(find.byTooltip('Booking Baru'), findsNothing);
  expect(find.text('Pengeluaran / Target'), findsNothing);
  expect(find.text('Pengeluaran'), findsNWidgets(2));

  final financeHeroWidth = tester
      .getSize(
        find.ancestor(
          of: find.text('Kas Bersih Bulan Ini'),
          matching: find.byType(BentoCard),
        ),
      )
      .width;
  expect(financeHeroWidth, closeTo(viewportSize.width - 32, 0.5));
  expect(find.textContaining('Belum ada pengeluaran di bulan ini.'), findsOneWidget);

  await tester.tap(find.text('Pengeluaran').first);
  await tester.pumpAndSettle();

  expect(find.text('Catat Pengeluaran'), findsOneWidget);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nominal Pengeluaran (Rp) *'),
    '50000',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Keterangan *'),
    'Token lampu GOR',
  );

  final saveExpBtn = find.text('Simpan Pengeluaran');
  await tester.ensureVisible(saveExpBtn);
  await tester.tap(saveExpBtn);
  await tester.pumpAndSettle();

  expect(find.text('Token lampu GOR'), findsOneWidget);
  expect(find.text('Rp 50.000'), findsOneWidget);
  // Kas Bersih = 160.000 - 50.000 = 110.000
  expect(find.text('Rp 110.000'), findsOneWidget);

  // 6. Switch to Lainnya -> verify FAB hidden, Customer Directory preview + screen, Kelola Lapangan, Jam Operasional, backup, and Reset Semua Data
  await tester.tap(find.text('Lainnya'));
  await tester.pumpAndSettle();
  expect(find.byTooltip('Booking Baru'), findsNothing);
  // Dismiss any persistent SnackBar with action (e.g. "Lihat Nota") before tapping lower controls
  ScaffoldMessenger.of(tester.element(find.text('Pelanggan & Pengaturan')))
      .clearSnackBars();
  await tester.pumpAndSettle();

  // Verify compact Direktori Pelanggan preview card (1 customer + Lihat Semua Pelanggan)
  expect(find.text('Direktori Pelanggan'), findsOneWidget);
  expect(find.text('1'), findsOneWidget);
  expect(find.text('Raka Wijaya'), findsOneWidget);
  expect(find.text('Lihat Semua Pelanggan →'), findsOneWidget);

  // Open dedicated CustomerDirectoryScreen, add 3 customers (total 4), search, delete, and return
  await tester.tap(find.text('Lihat Semua Pelanggan →'));
  await tester.pumpAndSettle();
  expect(find.text('Direktori Pelanggan'), findsOneWidget);
  expect(find.text('Cari nama atau nomor WhatsApp...'), findsOneWidget);

  Future<void> addDirectoryCustomer(String name, String phone) async {
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pelanggan *'),
      name,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      phone,
    );
    await tester.tap(find.text('Simpan Pelanggan'));
    await tester.pumpAndSettle();
  }

  await addDirectoryCustomer('Andi Pratama', '081211112222');
  await addDirectoryCustomer('Budi Santoso', '081233334444');
  await addDirectoryCustomer('Citra Lestari', '081255556666');

  // Filter via sticky search bar by name, then by phone substring
  await tester.enterText(
    find.byType(TextField),
    'Budi',
  );
  await tester.pumpAndSettle();
  expect(find.text('Budi Santoso'), findsOneWidget);
  expect(find.text('Andi Pratama'), findsNothing);

  await tester.enterText(
    find.byType(TextField),
    '8125555',
  );
  await tester.pumpAndSettle();
  expect(find.text('Citra Lestari'), findsOneWidget);
  expect(find.text('Budi Santoso'), findsNothing);

  await tester.tap(find.byTooltip('Hapus pencarian'));
  await tester.pumpAndSettle();
  expect(find.text('Andi Pratama'), findsOneWidget);
  expect(find.text('Citra Lestari'), findsOneWidget);

  // Edit Budi Santoso: first test duplicate phone guard, then save updated name & notes
  await tester.tap(find.byTooltip('Opsi Budi Santoso'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Ubah'));
  await tester.pumpAndSettle();
  expect(find.text('Ubah Pelanggan'), findsOneWidget);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
    '081211112222', // Andi Pratama's phone
  );
  await tester.tap(find.text('Simpan Perubahan'));
  await tester.pumpAndSettle();
  expect(
    find.text('Nomor WhatsApp sudah terdaftar pada pelanggan lain.'),
    findsOneWidget,
  );

  // Restore Budi's phone and update name
  await tester.enterText(
    find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
    '081233334444',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama Pelanggan *'),
    'Budi Santoso VIP',
  );
  await tester.tap(find.text('Simpan Perubahan'));
  await tester.pumpAndSettle();
  expect(find.text('Budi Santoso VIP'), findsOneWidget);

  // Return to MoreScreen -> verify count badge is 4 and preview caps at 3 customers
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.text('4'), findsOneWidget);
  expect(find.byTooltip('Chat WhatsApp'), findsNWidgets(3));

  // Re-open directory, delete Citra Lestari, then return
  await tester.tap(find.text('Lihat Semua Pelanggan →'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Opsi Citra Lestari'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hapus'));
  await tester.pumpAndSettle();
  expect(find.text('Hapus Pelanggan?'), findsOneWidget);
  await tester.tap(find.text('Ya, Hapus'));
  await tester.pumpAndSettle();
  expect(find.text('Citra Lestari'), findsNothing);

  await tester.pageBack();
  await tester.pumpAndSettle();
  ScaffoldMessenger.of(tester.element(find.text('Pelanggan & Pengaturan')))
      .clearSnackBars();
  await tester.pumpAndSettle();
  expect(find.text('3'), findsOneWidget);

  final moreScroll = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(
    find.text('Jam Operasional'),
    250,
    scrollable: moreScroll,
  );
  expect(find.text('Pengaturan GOR'), findsOneWidget);
  expect(find.text('Profil GOR & Nota'), findsOneWidget);
  expect(find.text('Tarif Sewa Default'), findsOneWidget);
  expect(find.text('Kelola Lapangan'), findsOneWidget);
  expect(find.text('2 lapangan aktif'), findsOneWidget);
  expect(find.text('Jam Operasional'), findsOneWidget);
  expect(find.text('07:00 – 22:00'), findsOneWidget);

  // 6a. Manage courts: add court, rename, delete empty court, deactivate booked court, prevent 0 active courts
  await tester.tap(find.text('Kelola Lapangan'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Tambah Lapangan'));
  await tester.pumpAndSettle();
  // Auto-suggested name should be "Lapangan 3"
  expect(find.text('Lapangan 3'), findsOneWidget);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Tarif Khusus / Jam (Opsional)'),
    '100000',
  );
  await tester.tap(find.text('Simpan'));
  await tester.pumpAndSettle();
  expect(find.text('Lapangan 3'), findsOneWidget);
  expect(find.text('Rp 100.000 / jam (Khusus)'), findsOneWidget);

  // Edit Lapangan 3 -> VIP A
  await tester.tap(find.byTooltip('Ubah Lapangan 3'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama Lapangan *'),
    'VIP A',
  );
  await tester.tap(find.text('Simpan'));
  await tester.pumpAndSettle();
  expect(find.text('VIP A'), findsOneWidget);

  // Delete VIP A (0 bookings)
  await tester.tap(find.byTooltip('Hapus VIP A'));
  await tester.pumpAndSettle();
  expect(find.text('Hapus Lapangan?'), findsOneWidget);
  await tester.tap(find.text('Ya, Hapus'));
  await tester.pumpAndSettle();
  expect(find.text('VIP A'), findsNothing);

  // Deactivate Lapangan 2 (has 1 booking, uses Switch)
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
  expect(find.text('Nonaktif'), findsOneWidget);

  // Trying to delete Lapangan 1 (last active court) must be blocked
  await tester.tap(find.byTooltip('Hapus Lapangan 1'));
  await tester.pumpAndSettle();
  expect(find.text('Minimal harus ada 1 lapangan aktif.'), findsOneWidget);
  expect(find.text('Lapangan 1'), findsOneWidget);

  // Re-activate Lapangan 2 and close sheet
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Tutup'));
  await tester.pumpAndSettle();

  // 6b. Operating hours: validate close > open and update to 08:00 – 20:00
  await tester.tap(find.text('Jam Operasional'));
  await tester.pumpAndSettle();

  // Set Jam Buka = 23:00 (invalid since Jam Tutup = 22:00)
  await tester.tap(find.byType(DropdownButtonFormField<int>).first);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('23:00'),
    150,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text('23:00'));
  await tester.pumpAndSettle();
  expect(
    find.text('Jam tutup harus lebih besar dari jam buka.'),
    findsOneWidget,
  );

  // Set Jam Buka = 08:00 and Jam Tutup = 20:00
  await tester.tap(find.byType(DropdownButtonFormField<int>).first);
  await tester.pumpAndSettle();
  final openMenuScroll = find.byType(Scrollable).last;
  final openHourItem = find.descendant(
    of: openMenuScroll,
    matching: find.text('08:00'),
  );
  await tester.scrollUntilVisible(
    openHourItem,
    -150,
    scrollable: openMenuScroll,
  );
  await tester.tap(openHourItem);
  await tester.pumpAndSettle();

  await tester.tap(find.byType(DropdownButtonFormField<int>).last);
  await tester.pumpAndSettle();
  final closeMenuScroll = find.byType(Scrollable).last;
  final closeHourItem = find.descendant(
    of: closeMenuScroll,
    matching: find.text('20:00'),
  );
  await tester.scrollUntilVisible(
    closeHourItem,
    -150,
    scrollable: closeMenuScroll,
  );
  await tester.tap(closeHourItem);
  await tester.pumpAndSettle();

  await tester.tap(find.text('Simpan'));
  await tester.pumpAndSettle();

  expect(find.text('08:00 – 20:00'), findsOneWidget);
  ScaffoldMessenger.of(tester.element(find.text('Jam Operasional')))
      .clearSnackBars();
  await tester.pumpAndSettle();

  // Verify Jadwal uses dynamic hours (08:00..19:00, no 07:00 or 21:00) and BookingFormSheet constrains duration
  await tester.tap(find.text('Jadwal'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lap 1'));
  await tester.pumpAndSettle();

  final updatedTimeline = find.byType(Scrollable).last;
  await tester.scrollUntilVisible(
    find.text('08:00'),
    -250,
    scrollable: updatedTimeline,
  );
  await tester.drag(updatedTimeline, const Offset(0, 150));
  await tester.pumpAndSettle();
  expect(find.text('07:00'), findsNothing);
  expect(find.text('08:00'), findsOneWidget);

  await tester.scrollUntilVisible(
    find.text('19:00'),
    250,
    scrollable: updatedTimeline,
  );
  await tester.drag(updatedTimeline, const Offset(0, -150));
  await tester.pumpAndSettle();
  expect(find.text('21:00'), findsNothing);

  // Tap 19:00 empty slot on Lap 1 -> max duration before 20:00 close is 1 Jam
  await tester.tap(find.text('Kosong · + Pesan').last);
  await tester.pumpAndSettle();
  expect(find.text('1 Jam'), findsOneWidget);
  expect(find.text('2 Jam'), findsNothing);
  await tester.tap(find.byTooltip('Tutup'));
  await tester.pumpAndSettle();

  // Switch back to Lainnya for backup & Reset Semua Data checks
  await tester.tap(find.text('Lainnya'));
  await tester.pumpAndSettle();

  await tester.scrollUntilVisible(
    find.text('Reset Semua Data'),
    250,
    scrollable: moreScroll,
  );
  await tester.drag(moreScroll, const Offset(0, -250));
  await tester.pumpAndSettle();

  expect(find.text('Cadangkan Data (.JSON)'), findsOneWidget);
  expect(find.text('Bagikan'), findsOneWidget);
  expect(find.text('Pulihkan'), findsOneWidget);
  expect(find.text('Reset Semua Data'), findsOneWidget);
  expect(find.text('Hapus Data Demo'), findsNothing);

  // Trigger Reset Semua Data -> confirm -> verify customer directory empty state
  await tester.tap(find.text('Reset Semua Data'));
  await tester.pumpAndSettle();
  expect(find.text('Reset Semua Data?'), findsOneWidget);
  await tester.tap(find.text('Ya, Reset Data'));
  await tester.pumpAndSettle();

  await tester.scrollUntilVisible(
    find.textContaining('Belum ada pelanggan tersimpan.'),
    -250,
    scrollable: moreScroll,
  );
  expect(
    find.textContaining('Belum ada pelanggan tersimpan.'),
    findsOneWidget,
  );

  // Assert no overflow errors occurred on this viewport
  expect(overflowErrors, isEmpty);
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  testWidgets('Full Shuttlo flow passes on small viewport (360x800)',
      (tester) async {
    await _runFullAppFlow(tester, const Size(360, 800));
  });

  testWidgets('Full Shuttlo flow passes on standard viewport (412x915)',
      (tester) async {
    await _runFullAppFlow(tester, const Size(412, 915));
  });

  testWidgets(
      'All modal bottom sheets clear Android system navigation bar and avoid double keyboard padding',
      (tester) async {
    const viewport = Size(360, 800);
    const navBarHeight = 48.0;
    const keyboardHeight = 300.0;

    final store = _InMemoryStore();
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = const FakeViewPadding(bottom: navBarHeight);
    tester.view.padding = const FakeViewPadding(bottom: navBarHeight);
    tester.view.viewInsets = FakeViewPadding.zero;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewPadding();
      tester.view.resetPadding();
      tester.view.resetViewInsets();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(_FakeAppDatabase(store)),
          bookingRepositoryProvider
              .overrideWithValue(_FakeBookingRepository(store)),
          customerRepositoryProvider
              .overrideWithValue(_FakeCustomerRepository(store)),
          expenseRepositoryProvider
              .overrideWithValue(_FakeExpenseRepository(store)),
          backupRepositoryProvider
              .overrideWithValue(_FakeBackupRepository(store)),
        ],
        child: const ShuttloApp(),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> expectButtonClearsNavBar(Finder textFinder) async {
      final primaryFinder = find.ancestor(
        of: textFinder,
        matching: find.byType(PrimaryPillButton),
      );
      final secondaryFinder = find.ancestor(
        of: textFinder,
        matching: find.byType(SecondaryPillButton),
      );
      final target = primaryFinder.evaluate().isNotEmpty
          ? primaryFinder
          : (secondaryFinder.evaluate().isNotEmpty
              ? secondaryFinder
              : textFinder);
      final sheetScroll = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      if (sheetScroll.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          target,
          150,
          scrollable: sheetScroll.first,
        );
        await tester.drag(sheetScroll.first, const Offset(0, -100));
        await tester.pumpAndSettle();
      }
      final bottomY = tester.getBottomLeft(target).dy;
      expect(
        bottomY,
        lessThanOrEqualTo(viewport.height - navBarHeight - 16),
      );
    }

    // 1. BookingFormSheet (Booking Baru)
    await tester.tap(find.byTooltip('Booking Baru'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Pemesan *'),
      'Raka Wijaya',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'No. HP / WhatsApp *'),
      '081234567890',
    );
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Simpan Booking'));
    await tester.tap(find.text('Simpan Booking'));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.text('Shuttlo'))).clearSnackBars();
    await tester.pumpAndSettle();

    Future<void> closeSheet() async {
      Navigator.of(tester.element(find.byType(BottomSheet).last)).pop();
      await tester.pumpAndSettle();
    }

    // 2. BookingDetailSheet (Nota & Bayar)
    await tester.tap(find.text('Raka Wijaya'));
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Bagikan / Simpan Nota'));
    await closeSheet();

    // 3. ExpenseFormSheet (Catat Pengeluaran)
    await tester.tap(find.text('Kas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengeluaran').first);
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Simpan Pengeluaran'));
    await closeSheet();

    // 4. CustomerFormSheet (Tambah Pelanggan) + verify no double padding with keyboard open
    await tester.tap(find.text('Lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Simpan Pelanggan'));

    // Simulate open software keyboard (viewPadding stays 48, padding becomes 0, viewInsets becomes 300)
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
    await tester.pumpAndSettle();
    final kbBottomY = tester
        .getBottomLeft(
          find.ancestor(
            of: find.text('Simpan Pelanggan'),
            matching: find.byType(PrimaryPillButton),
          ),
        )
        .dy;
    expect(kbBottomY, lessThanOrEqualTo(viewport.height - keyboardHeight));
    // Must NOT include an extra 48px navBarHeight padding on top of the keyboard
    expect(
      kbBottomY,
      greaterThan(viewport.height - keyboardHeight - navBarHeight),
    );

    tester.view.viewInsets = FakeViewPadding.zero;
    tester.view.padding = const FakeViewPadding(bottom: navBarHeight);
    await tester.pumpAndSettle();
    await closeSheet();

    // 5. _HallProfileSheet (Profil GOR & Nota)
    await tester.tap(find.text('Profil GOR & Nota'));
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Simpan Profil'));
    await closeSheet();

    // 6. _ManageCourtsSheet (Kelola Lapangan)
    await tester.tap(find.text('Kelola Lapangan'));
    await tester.pumpAndSettle();
    await expectButtonClearsNavBar(find.text('Tambah Lapangan'));
    await closeSheet();
  });

  testWidgets(
      'HomeScreen reflects real-time occupancy across past, active, upcoming bookings and refreshes on timer/resume',
      (tester) async {
    const viewport = Size(360, 800);
    final overflowErrors = <FlutterErrorDetails>[];
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.toString().contains('overflowed') ||
          details.toString().contains('RenderFlex')) {
        overflowErrors.add(details);
      }
      originalOnError?.call(details);
    };

    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      FlutterError.onError = originalOnError;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final store = _InMemoryStore();
    var mockedNow = DateTime(2026, 12, 2, 12, 0);

    Booking buildTodayBooking({
      required int id,
      required int courtId,
      required String name,
      required int startHour,
      required int duration,
    }) {
      final total = duration * 80000;
      return Booking(
        id: id,
        receiptCode: '#SH-${1000 + id}',
        courtId: courtId,
        customerId: id,
        customerName: name,
        customerPhone: '628123456789$id',
        date: '2026-12-02',
        startHour: startHour,
        duration: duration,
        endHour: startHour + duration,
        hourlyRate: 80000,
        totalAmount: total,
        dpAmount: total,
        remainingAmount: 0,
        paymentStatus: PaymentStatus.lunas,
        createdAt: '2026-12-02T08:00:00.000',
        updatedAt: '2026-12-02T08:00:00.000',
      );
    }

    // Scenario A: Booking 10:00–11:00 on Lap 1 checked at 12:00 -> Kosong, 0/2 Terisi, row tagged Selesai
    store.bookings.add(
      buildTodayBooking(
        id: 1,
        courtId: 1,
        name: 'Budi Pagi',
        startHour: 10,
        duration: 1,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => mockedNow),
          appDatabaseProvider.overrideWithValue(_FakeAppDatabase(store)),
          bookingRepositoryProvider
              .overrideWithValue(_FakeBookingRepository(store)),
          customerRepositoryProvider
              .overrideWithValue(_FakeCustomerRepository(store)),
          expenseRepositoryProvider
              .overrideWithValue(_FakeExpenseRepository(store)),
          backupRepositoryProvider
              .overrideWithValue(_FakeBackupRepository(store)),
        ],
        child: const ShuttloApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0/2 Terisi'), findsOneWidget);
    expect(find.text('Kosong'), findsNWidgets(2));
    expect(find.text('Dipakai'), findsNothing);
    expect(find.textContaining('Berikut:'), findsNothing);
    expect(find.text('Budi Pagi'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);

    // Scenario B: Booking 10:00–12:00 on Lap 1 checked at 11:00 -> Dipakai, s/d 12:00, 1/2 Terisi, Main badge
    // Plus Scenario C: Upcoming 18:00–20:00 on Lap 2 -> Kosong + Berikut: 18:00
    store.bookings
      ..clear()
      ..addAll([
        buildTodayBooking(
          id: 2,
          courtId: 1,
          name: 'Andi Aktif',
          startHour: 10,
          duration: 2,
        ),
        buildTodayBooking(
          id: 3,
          courtId: 2,
          name: 'Citra Malam',
          startHour: 18,
          duration: 2,
        ),
      ]);
    mockedNow = DateTime(2026, 12, 2, 11, 0);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ShuttloApp)),
    );
    container.read(currentTimeProvider.notifier).refresh();
    container.read(dataVersionProvider.notifier).bump();
    await tester.pumpAndSettle();

    expect(find.text('1/2 Terisi'), findsOneWidget);
    expect(find.text('Dipakai'), findsOneWidget);
    expect(find.text('s/d 12:00'), findsOneWidget);
    expect(find.text('Kosong'), findsOneWidget);
    expect(find.text('Berikut: 18:00'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('Selesai'), findsNothing);

    // Advance time past 12:00 and let the 1-minute Timer.periodic tick automatically
    mockedNow = DateTime(2026, 12, 2, 12, 0);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();

    expect(find.text('0/2 Terisi'), findsOneWidget);
    expect(find.text('Dipakai'), findsNothing);
    expect(find.text('Kosong'), findsNWidgets(2));
    expect(find.text('Berikut: 18:00'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);
    expect(find.text('Main'), findsNothing);

    // Advance to 18:30 and simulate app resume -> Lap 2 becomes Dipakai s/d 20:00 (1/2 Terisi)
    mockedNow = DateTime(2026, 12, 2, 18, 30);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('1/2 Terisi'), findsOneWidget);
    expect(find.text('Dipakai'), findsOneWidget);
    expect(find.text('s/d 20:00'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('Selesai'), findsOneWidget);

    // Also verify 4-court strip with occupied + upcoming + free tiles has zero overflow on 360x800
    store.courts.addAll(const [
      Court(id: 3, name: 'Lapangan 3', sortOrder: 3),
      Court(id: 4, name: 'Lapangan 4', sortOrder: 4),
    ]);
    store.bookings.add(
      buildTodayBooking(
        id: 4,
        courtId: 3,
        name: 'Doni Malam',
        startHour: 20,
        duration: 1,
      ),
    );
    container.read(dataVersionProvider.notifier).bump();
    await tester.pumpAndSettle();

    expect(find.text('1/4 Terisi'), findsOneWidget);
    expect(find.text('Berikut: 20:00'), findsOneWidget);
    expect(overflowErrors, isEmpty);
  });

  testWidgets('Desktop/tablet wide viewport (> 500px) centers Shuttlo in 430px shell',
      (tester) async {
    const desktopViewport = Size(1280, 800);
    final store = _InMemoryStore();
    tester.view.physicalSize = desktopViewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(_FakeAppDatabase(store)),
          bookingRepositoryProvider
              .overrideWithValue(_FakeBookingRepository(store)),
          customerRepositoryProvider
              .overrideWithValue(_FakeCustomerRepository(store)),
          expenseRepositoryProvider
              .overrideWithValue(_FakeExpenseRepository(store)),
          backupRepositoryProvider
              .overrideWithValue(_FakeBackupRepository(store)),
        ],
        child: const ShuttloApp(),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();

    final shellFinder = find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxWidth == 430,
    );
    expect(tester.getSize(shellFinder).width, 430);
    expect(tester.getSize(find.byType(Scaffold).first).width, 428);
    expect(find.text('Shuttlo'), findsOneWidget);
  });
}
