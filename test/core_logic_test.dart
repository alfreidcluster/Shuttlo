import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shuttlo/core/utils/phone_formatter.dart';
import 'package:shuttlo/core/utils/whatsapp_helper.dart';
import 'package:shuttlo/core/widgets/status_badge.dart';
import 'package:shuttlo/data/database/app_database.dart';
import 'package:shuttlo/data/models/booking.dart';
import 'package:shuttlo/data/models/court.dart';
import 'package:shuttlo/data/models/customer.dart';
import 'package:shuttlo/data/models/expense.dart';
import 'package:shuttlo/data/repositories/backup_repository.dart';
import 'package:shuttlo/providers/booking_provider.dart';

Booking _makeBooking({
  int id = 1,
  int courtId = 1,
  String date = '2026-12-02',
  int startHour = 18,
  int duration = 2,
  int hourlyRate = 80000,
  int dpAmount = 0,
  String phone = '6281234567890',
  String status = 'active',
  String? notes = 'Tambah 1 slop kok',
}) {
  final total = Booking.calculateTotal(
    duration: duration,
    hourlyRate: hourlyRate,
  );
  final remaining = Booking.calculateRemaining(
    totalAmount: total,
    dpAmount: dpAmount,
  );
  final paymentStatus = Booking.derivePaymentStatus(
    totalAmount: total,
    dpAmount: dpAmount,
  );
  return Booking(
    id: id,
    receiptCode: '#SH-${1000 + id}',
    courtId: courtId,
    customerId: 1,
    customerName: 'Andi Pratama',
    customerPhone: phone,
    date: date,
    startHour: startHour,
    duration: duration,
    endHour: startHour + duration,
    hourlyRate: hourlyRate,
    totalAmount: total,
    dpAmount: dpAmount,
    remainingAmount: remaining,
    paymentStatus: paymentStatus,
    status: status,
    notes: notes,
    createdAt: '2026-12-02T10:00:00.000',
    updatedAt: '2026-12-02T10:00:00.000',
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('Double-booking prevention', () {
    final existing = [
      _makeBooking(
        id: 1,
        courtId: 1,
        date: '2026-12-02',
        startHour: 18,
        duration: 2,
      ),
    ];

    test('blocks exact match slot on same court and date', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 18,
        duration: 2,
      );
      expect(conflict, isNotNull);
      expect(conflict!.id, 1);
    });

    test('blocks partial overlap (start inside and end inside)', () {
      expect(
        Booking.findConflict(
          existingBookings: existing,
          date: '2026-12-02',
          courtId: 1,
          startHour: 19,
          duration: 2,
        ),
        isNotNull,
      );
      expect(
        Booking.findConflict(
          existingBookings: existing,
          date: '2026-12-02',
          courtId: 1,
          startHour: 17,
          duration: 2,
        ),
        isNotNull,
      );
    });

    test('blocks wrapping hours around existing booking', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 17,
        duration: 4,
      );
      expect(conflict, isNotNull);
    });

    test('allows back-to-back bookings (18-20 followed by 20-22)', () {
      expect(
        Booking.findConflict(
          existingBookings: existing,
          date: '2026-12-02',
          courtId: 1,
          startHour: 20,
          duration: 2,
        ),
        isNull,
      );
      expect(
        Booking.findConflict(
          existingBookings: existing,
          date: '2026-12-02',
          courtId: 1,
          startHour: 16,
          duration: 2,
        ),
        isNull,
      );
    });

    test('allows same hours on different courts', () {
      expect(
        Booking.findConflict(
          existingBookings: existing,
          date: '2026-12-02',
          courtId: 2,
          startHour: 18,
          duration: 2,
        ),
        isNull,
      );
    });

    test('allows same court and hour on a different date and handles 24:00 boundary', () {
      final lateBookings = [
        _makeBooking(
          id: 10,
          courtId: 1,
          date: '2026-12-02',
          startHour: 22,
          duration: 2, // 22:00 - 24:00
        ),
        _makeBooking(
          id: 11,
          courtId: 1,
          date: '2026-12-02',
          startHour: 19,
          duration: 1, // 19:00 - 20:00
        ),
      ];

      // Different date has no conflict
      expect(
        Booking.findConflict(
          existingBookings: lateBookings,
          date: '2026-12-03',
          courtId: 1,
          startHour: 22,
          duration: 2,
        ),
        isNull,
      );

      // 20:00 - 22:00 fits cleanly between 19-20 and 22-24
      expect(
        Booking.findConflict(
          existingBookings: lateBookings,
          date: '2026-12-02',
          courtId: 1,
          startHour: 20,
          duration: 2,
        ),
        isNull,
      );

      // Extending booking 11 (19:00) to 4 hours overlaps booking 10 (22:00) even with excludeBookingId=11
      final conflict = Booking.findConflict(
        existingBookings: lateBookings,
        date: '2026-12-02',
        courtId: 1,
        startHour: 19,
        duration: 4,
        excludeBookingId: 11,
      );
      expect(conflict?.id, 10);
    });
  });

  group('DP, remaining balance & automatic payment status', () {
    test('derives Lunas when dp >= total', () {
      final total = Booking.calculateTotal(duration: 2, hourlyRate: 80000);
      expect(total, 160000);
      expect(
        Booking.calculateRemaining(totalAmount: total, dpAmount: 160000),
        0,
      );
      expect(
        Booking.derivePaymentStatus(totalAmount: total, dpAmount: 160000),
        PaymentStatus.lunas,
      );
      expect(
        Booking.calculateRemaining(totalAmount: total, dpAmount: 200000),
        0,
      );
      expect(
        Booking.derivePaymentStatus(totalAmount: total, dpAmount: 200000),
        PaymentStatus.lunas,
      );
    });

    test('derives DP when 0 < dp < total', () {
      final total = Booking.calculateTotal(duration: 2, hourlyRate: 80000);
      expect(
        Booking.calculateRemaining(totalAmount: total, dpAmount: 80000),
        80000,
      );
      expect(
        Booking.derivePaymentStatus(totalAmount: total, dpAmount: 80000),
        PaymentStatus.dp,
      );
    });

    test('derives Belum Bayar when dp == 0', () {
      final total = Booking.calculateTotal(duration: 2, hourlyRate: 80000);
      expect(
        Booking.calculateRemaining(totalAmount: total, dpAmount: 0),
        160000,
      );
      expect(
        Booking.derivePaymentStatus(totalAmount: total, dpAmount: 0),
        PaymentStatus.belumBayar,
      );
    });

    test('copyWith clearNotes clears existing notes cleanly', () {
      final original = _makeBooking(notes: 'Bawa raket cadangan');
      expect(original.notes, 'Bawa raket cadangan');
      final cleared = original.copyWith(clearNotes: true);
      expect(cleared.notes, isNull);
    });
  });

  group('Indonesian phone normalization & WhatsApp receipt URL', () {
    test('normalizes 08xxx, +628xxx, and 8xxx to 628xxx', () {
      expect(PhoneFormatter.normalize('0812-3456-7890'), '6281234567890');
      expect(PhoneFormatter.normalize('+62 812 3456 7890'), '6281234567890');
      expect(PhoneFormatter.normalize('81234567890'), '6281234567890');
    });

    test('formats Lunas receipt with notes and omits payment info', () {
      final booking = _makeBooking(
        id: 1,
        courtId: 1,
        dpAmount: 160000,
        notes: 'Tambah 1 slop kok',
      );
      final text = WhatsAppHelper.buildReceiptText(
        booking,
        hallName: 'GOR Jaya Sakti',
        paymentInfo: 'BCA 1234567890 a.n. Admin GOR',
      );

      expect(text, startsWith('*GOR JAYA SAKTI*\n_Nota Booking · #SH-1001_'));
      expect(text, contains('*Detail Jadwal*'));
      expect(text, contains('• Pelanggan: *Andi Pratama*'));
      expect(text, contains('• Lapangan: *Lapangan 1*'));
      expect(text, contains('• Jam: 18:00 – 20:00 (2 jam)'));
      expect(text, isNot(contains('No. HP')));
      expect(text, contains('*Rincian Pembayaran*'));
      expect(text, contains('• Total: Rp 160.000'));
      expect(text, contains('• Dibayar: Rp 160.000'));
      expect(text, contains('• Sisa Bayar: Rp 0'));
      expect(text, contains('• Status: *LUNAS* ✅'));
      expect(text, contains('Catatan: _Tambah 1 slop kok_'));
      expect(text, isNot(contains('*Info Pelunasan:*')));
      expect(text, endsWith('Terima kasih telah bermain di *GOR Jaya Sakti*!'));
    });

    test('formats DP receipt with payment info and omits blank notes', () {
      final booking = _makeBooking(
        id: 2,
        courtId: 3,
        dpAmount: 80000,
        phone: '0812-3456-7890',
        notes: '   ',
      );
      final uri = WhatsAppHelper.buildReceiptUri(
        booking,
        hallName: 'GOR Badminton Shuttlo',
        paymentInfo: 'BCA 1234567890 a.n. Admin GOR',
      );
      expect(uri, isNotNull);
      expect(uri!.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/6281234567890');

      final text = uri.queryParameters['text']!;
      expect(text, contains('*GOR BADMINTON SHUTTLO*'));
      expect(text, contains('#SH-1002'));
      expect(text, contains('• Lapangan: *Lapangan 3*'));
      expect(text, contains('• Sisa Bayar: *Rp 80.000*'));
      expect(text, contains('• Status: *DP* ⏳'));
      expect(text, isNot(contains('Catatan:')));
      expect(
        text,
        contains('\n*Info Pelunasan:*\nBCA 1234567890 a.n. Admin GOR'),
      );
    });

    test('formats Belum Bayar receipt without payment info when empty', () {
      final booking = _makeBooking(
        id: 3,
        courtId: 2,
        dpAmount: 0,
        notes: null,
      );
      final text = WhatsAppHelper.buildReceiptText(booking);

      expect(text, contains('• Status: *BELUM BAYAR* ❗'));
      expect(text, contains('• Sisa Bayar: *Rp 160.000*'));
      expect(text, isNot(contains('Catatan:')));
      expect(text, isNot(contains('*Info Pelunasan:*')));
    });

    test('generates direct chat URI and returns null for empty phone', () {
      final chatUri =
          WhatsAppHelper.buildDirectChatUri('08123456789', name: 'Budi');
      expect(chatUri, isNotNull);
      expect(chatUri!.path, '/628123456789');
      expect(chatUri.queryParameters['text'], contains('Budi'));

      expect(WhatsAppHelper.buildDirectChatUri(''), isNull);
    });
  });

  group('JSON backup export & restore round-trip integrity', () {
    final repo = BackupRepository(AppDatabase.instance);

    test('exports, validates, and restores models including courts & settings without data loss', () {
      final customer = Customer(
        id: 1,
        name: 'Budi Santoso',
        phone: '6285678901234',
        notes: 'Member rutin',
        createdAt: '2026-12-02T09:00:00.000',
        updatedAt: '2026-12-02T09:00:00.000',
      );
      final booking = _makeBooking(id: 5, courtId: 2, dpAmount: 80000);
      final expense = Expense(
        id: 1,
        category: 'Listrik',
        amount: 250000,
        date: '2026-12-02',
        description: 'Token listrik',
        createdAt: '2026-12-02T09:30:00.000',
      );
      const customCourt = Court(
        id: 3,
        name: 'VIP A',
        hourlyRate: 120000,
        isActive: false,
        sortOrder: 3,
      );

      final payload = repo.buildBackupPayload(
        courts: [
          const Court(id: 1, name: 'Lapangan 1', sortOrder: 1).toMap(),
          const Court(id: 2, name: 'Lapangan 2', sortOrder: 2).toMap(),
          customCourt.toMap(),
        ],
        customers: [customer.toMap()],
        bookings: [booking.toMap()],
        expenses: [expense.toMap()],
        settings: [
          {'key': 'default_hourly_rate', 'value': '95000'},
          {'key': 'hall_name', 'value': 'GOR Juara'},
          {'key': 'payment_info', 'value': 'BCA 999888'},
          {'key': 'open_hour', 'value': '8'},
          {'key': 'close_hour', 'value': '23'},
        ],
        exportedAt: DateTime(2026, 12, 2, 12, 0),
      );

      final jsonString = repo.encodeBackupJson(payload);
      final validated = repo.validateBackupJson(jsonString);

      expect(validated['metadata']['app'], 'shuttlo');
      expect(
        validated['metadata']['schema_version'],
        AppDatabase.schemaVersion,
      );

      final restoredCourts = (validated['courts'] as List)
          .map((e) => Court.fromMap(e as Map<String, dynamic>))
          .toList();
      final restoredCustomer = Customer.fromMap(
        (validated['customers'] as List).first as Map<String, dynamic>,
      );
      final restoredBooking = Booking.fromMap(
        (validated['bookings'] as List).first as Map<String, dynamic>,
      );
      final restoredExpense = Expense.fromMap(
        (validated['expenses'] as List).first as Map<String, dynamic>,
      );
      final restoredSettings = {
        for (final row in validated['app_settings'] as List)
          (row as Map<String, dynamic>)['key'] as String:
              row['value'] as String,
      };

      expect(restoredCourts.length, 3);
      expect(restoredCourts[2].name, 'VIP A');
      expect(restoredCourts[2].hourlyRate, 120000);
      expect(restoredCourts[2].isActive, isFalse);

      expect(restoredCustomer.id, customer.id);
      expect(restoredCustomer.name, customer.name);
      expect(restoredCustomer.phone, customer.phone);

      expect(restoredBooking.receiptCode, booking.receiptCode);
      expect(restoredBooking.courtId, booking.courtId);
      expect(restoredBooking.totalAmount, booking.totalAmount);
      expect(restoredBooking.dpAmount, booking.dpAmount);
      expect(restoredBooking.remainingAmount, booking.remainingAmount);
      expect(restoredBooking.paymentStatus, booking.paymentStatus);

      expect(restoredExpense.category, expense.category);
      expect(restoredExpense.amount, expense.amount);
      expect(restoredExpense.description, expense.description);

      expect(restoredSettings['hall_name'], 'GOR Juara');
      expect(restoredSettings['open_hour'], '8');
      expect(restoredSettings['close_hour'], '23');
    });

    test('formats backup filename as shuttlo-backup-YYYYMMDD-HHmm.json', () {
      expect(
        repo.buildBackupFileName(DateTime(2026, 12, 2, 9, 5)),
        'shuttlo-backup-20261202-0905.json',
      );
    });

    test('rejects malformed or incompatible backup JSON', () {
      expect(
        () => repo.validateBackupJson('[]'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => repo.validateBackupJson('{"not":"valid"}'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => repo.validateBackupJson(
          '{"metadata":{"schema_version":999},"courts":[],"customers":[],"bookings":[],"expenses":[]}',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts backward-compatible v1 backup JSON without sort_order or hours', () {
      final v1Json = '''
      {
        "metadata": {"app": "shuttlo", "schema_version": 1},
        "courts": [{"id": 1, "name": "Lapangan 1", "hourly_rate": 80000, "is_active": 1}],
        "customers": [],
        "bookings": [],
        "expenses": []
      }
      ''';
      final validated = repo.validateBackupJson(v1Json);
      final court = Court.fromMap(
        (validated['courts'] as List).first as Map<String, dynamic>,
      );
      expect(court.id, 1);
      expect(court.sortOrder, 1);
      expect(court.isActive, isTrue);
    });
  });

  group('Court model & AppDatabase v2 defaults', () {
    test('defaults fresh install to 2 courts and 07:00-22:00 operating hours', () {
      expect(AppDatabase.schemaVersion, 2);
      expect(AppDatabase.defaultCourtCount, 2);
      expect(AppDatabase.defaultOpenHour, 7);
      expect(AppDatabase.defaultCloseHour, 22);
    });

    test('derives shortLabel and effectiveRate cleanly', () {
      const c1 = Court(id: 1, name: 'Lapangan 1', sortOrder: 1);
      const c2 = Court(
        id: 2,
        name: 'Court VIP',
        hourlyRate: 120000,
        isActive: false,
        sortOrder: 2,
      );

      expect(c1.shortLabel, 'Lap 1');
      expect(c1.effectiveRate(80000), 80000);
      expect(c2.shortLabel, 'Court VIP');
      expect(c2.effectiveRate(80000), 120000);

      final roundTrip = Court.fromMap(c2.toMap());
      expect(roundTrip.name, 'Court VIP');
      expect(roundTrip.hourlyRate, 120000);
      expect(roundTrip.isActive, isFalse);
      expect(roundTrip.sortOrder, 2);
    });

    test('uses custom courtName in WhatsApp receipt when provided', () {
      final booking = _makeBooking(id: 4, courtId: 2, dpAmount: 160000);
      final text = WhatsAppHelper.buildReceiptText(
        booking,
        courtName: 'Court VIP',
      );
      expect(text, contains('• Lapangan: *Court VIP*'));
    });
  });

  group('Real-time booking time status & court occupancy', () {
    const courts = [
      Court(id: 1, name: 'Lapangan 1', sortOrder: 1),
      Court(id: 2, name: 'Lapangan 2', sortOrder: 2),
    ];

    test('evaluates start/end boundaries and cancelled bookings accurately', () {
      final booking = _makeBooking(
        id: 1,
        courtId: 1,
        date: '2026-12-02',
        startHour: 10,
        duration: 2, // 10:00 - 12:00
      );

      // Before start
      expect(booking.isUpcomingAt(DateTime(2026, 12, 2, 9, 59)), isTrue);
      expect(booking.isActiveAt(DateTime(2026, 12, 2, 9, 59)), isFalse);
      expect(booking.timeStatusAt(DateTime(2026, 12, 2, 9, 59)), BookingTimeStatus.upcoming);

      // Exact start -> active
      expect(booking.isActiveAt(DateTime(2026, 12, 2, 10, 0)), isTrue);
      expect(booking.isUpcomingAt(DateTime(2026, 12, 2, 10, 0)), isFalse);
      expect(booking.timeStatusAt(DateTime(2026, 12, 2, 10, 0)), BookingTimeStatus.active);

      // Mid-slot -> active
      expect(booking.isActiveAt(DateTime(2026, 12, 2, 11, 0)), isTrue);

      // Exact end -> completed (no longer active)
      expect(booking.isActiveAt(DateTime(2026, 12, 2, 12, 0)), isFalse);
      expect(booking.isCompletedAt(DateTime(2026, 12, 2, 12, 0)), isTrue);
      expect(booking.timeStatusAt(DateTime(2026, 12, 2, 12, 0)), BookingTimeStatus.completed);

      // Cancelled booking is never active, upcoming, or completed
      final cancelled = booking.copyWith(status: 'cancelled');
      expect(cancelled.isActiveAt(DateTime(2026, 12, 2, 11, 0)), isFalse);
      expect(cancelled.isUpcomingAt(DateTime(2026, 12, 2, 9, 0)), isFalse);
      expect(cancelled.isCompletedAt(DateTime(2026, 12, 2, 12, 0)), isFalse);
    });

    test('handles 22:00-24:00 midnight rollover cleanly', () {
      final lateSlot = _makeBooking(
        id: 20,
        courtId: 1,
        date: '2026-12-02',
        startHour: 22,
        duration: 2,
      );
      expect(lateSlot.isActiveAt(DateTime(2026, 12, 2, 23, 59)), isTrue);
      expect(lateSlot.isActiveAt(DateTime(2026, 12, 3, 0, 0)), isFalse);
      expect(lateSlot.isCompletedAt(DateTime(2026, 12, 3, 0, 0)), isTrue);
    });

    test('completed booking (10:00-11:00) checked at 12:00 leaves court free (0/2)', () {
      final summary = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: [
          _makeBooking(
            id: 1,
            courtId: 1,
            date: '2026-12-02',
            startHour: 10,
            duration: 1,
          ),
        ],
        now: DateTime(2026, 12, 2, 12, 0),
      );

      expect(summary.occupiedCourtsCount, 0);
      expect(summary.courtOccupancies[1]!.isOccupied, isFalse);
      expect(summary.courtOccupancies[1]!.activeBooking, isNull);
      expect(summary.courtOccupancies[1]!.nextBooking, isNull);
    });

    test('active booking (10:00-12:00) checked at 11:00 marks court occupied (1/2)', () {
      final summary = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: [
          _makeBooking(
            id: 2,
            courtId: 1,
            date: '2026-12-02',
            startHour: 10,
            duration: 2,
          ),
        ],
        now: DateTime(2026, 12, 2, 11, 0),
      );

      expect(summary.occupiedCourtsCount, 1);
      expect(summary.courtOccupancies[1]!.isOccupied, isTrue);
      expect(summary.courtOccupancies[1]!.activeBooking?.endHour, 12);
      expect(summary.courtOccupancies[2]!.isOccupied, isFalse);
    });

    test('transitions same-court occupancy cleanly across past, active, and upcoming bookings', () {
      final dayBookings = [
        _makeBooking(id: 30, courtId: 1, date: '2026-12-02', startHour: 8, duration: 2),
        _makeBooking(id: 31, courtId: 1, date: '2026-12-02', startHour: 12, duration: 2),
        _makeBooking(id: 32, courtId: 1, date: '2026-12-02', startHour: 18, duration: 2),
      ];

      // At 11:00 -> past 08-10 done, 12-14 upcoming
      final at11 = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: dayBookings,
        now: DateTime(2026, 12, 2, 11, 0),
      );
      expect(at11.occupiedCourtsCount, 0);
      expect(at11.courtOccupancies[1]!.isOccupied, isFalse);
      expect(at11.courtOccupancies[1]!.nextBooking?.id, 31);

      // At 12:30 -> 12-14 is active
      final at1230 = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: dayBookings,
        now: DateTime(2026, 12, 2, 12, 30),
      );
      expect(at1230.occupiedCourtsCount, 1);
      expect(at1230.courtOccupancies[1]!.activeBooking?.id, 31);

      // At 15:00 -> 12-14 completed, 18-20 upcoming
      final at15 = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: dayBookings,
        now: DateTime(2026, 12, 2, 15, 0),
      );
      expect(at15.occupiedCourtsCount, 0);
      expect(at15.courtOccupancies[1]!.isOccupied, isFalse);
      expect(at15.courtOccupancies[1]!.nextBooking?.id, 32);
    });

    test('upcoming booking (18:00-20:00) checked at 12:00 marks court free with earliest nextBooking', () {
      final summary = CourtOccupancySummary.compute(
        activeCourts: courts,
        bookings: [
          _makeBooking(
            id: 3,
            courtId: 1,
            date: '2026-12-02',
            startHour: 18,
            duration: 2,
          ),
          _makeBooking(
            id: 4,
            courtId: 2,
            date: '2026-12-02',
            startHour: 19,
            duration: 1,
          ),
          _makeBooking(
            id: 5,
            courtId: 2,
            date: '2026-12-02',
            startHour: 15,
            duration: 1,
          ),
          _makeBooking(
            id: 6,
            courtId: 1,
            date: '2026-12-02',
            startHour: 13,
            duration: 1,
            status: 'cancelled',
          ),
        ],
        now: DateTime(2026, 12, 2, 12, 0),
      );

      expect(summary.occupiedCourtsCount, 0);
      expect(summary.courtOccupancies[1]!.isOccupied, isFalse);
      expect(summary.courtOccupancies[1]!.nextBooking?.startHour, 18);
      expect(summary.courtOccupancies[2]!.isOccupied, isFalse);
      expect(summary.courtOccupancies[2]!.nextBooking?.startHour, 15);
    });
  });
}
