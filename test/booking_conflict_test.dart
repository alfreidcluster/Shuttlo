import 'package:flutter_test/flutter_test.dart';
import 'package:shuttlo/core/utils/phone_formatter.dart';
import 'package:shuttlo/core/widgets/status_badge.dart';
import 'package:shuttlo/data/models/booking.dart';

Booking _sampleBooking({
  int id = 1,
  int courtId = 1,
  String date = '2026-12-02',
  int startHour = 18,
  int duration = 2,
  String status = 'active',
  int hourlyRate = 80000,
  int dpAmount = 0,
}) {
  final total = Booking.calculateTotal(
    duration: duration,
    hourlyRate: hourlyRate,
  );
  final remaining = Booking.calculateRemaining(
    totalAmount: total,
    dpAmount: dpAmount,
  );
  final payStatus = Booking.derivePaymentStatus(
    totalAmount: total,
    dpAmount: dpAmount,
  );
  return Booking(
    id: id,
    receiptCode: '#SH-${1000 + id}',
    courtId: courtId,
    customerName: 'Pemesan $id',
    customerPhone: '6281234567890',
    date: date,
    startHour: startHour,
    duration: duration,
    endHour: startHour + duration,
    hourlyRate: hourlyRate,
    totalAmount: total,
    dpAmount: dpAmount,
    remainingAmount: remaining,
    paymentStatus: payStatus,
    status: status,
    createdAt: '2026-12-02T10:00:00.000',
    updatedAt: '2026-12-02T10:00:00.000',
  );
}

void main() {
  group('Booking Anti-Conflict Validation', () {
    final existing = [
      _sampleBooking(id: 1, courtId: 1, date: '2026-12-02', startHour: 18, duration: 2),
    ];

    test('detects exact same slot conflict', () {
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

    test('detects partial overlap when new booking starts inside existing', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 19,
        duration: 2, // 19:00 - 21:00 overlaps 18:00 - 20:00
      );
      expect(conflict, isNotNull);
    });

    test('detects partial overlap when new booking ends inside existing', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 17,
        duration: 2, // 17:00 - 19:00 overlaps 18:00 - 20:00
      );
      expect(conflict, isNotNull);
    });

    test('detects overlap when new booking wraps existing booking', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 17,
        duration: 4, // 17:00 - 21:00 wraps 18:00 - 20:00
      );
      expect(conflict, isNotNull);
    });

    test('allows back-to-back booking right after existing (18-20 -> 20-22)', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 20,
        duration: 2,
      );
      expect(conflict, isNull);
    });

    test('allows back-to-back booking right before existing (16-18 -> 18-20)', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 1,
        startHour: 16,
        duration: 2,
      );
      expect(conflict, isNull);
    });

    test('allows same hour on a different court', () {
      final conflict = Booking.findConflict(
        existingBookings: existing,
        date: '2026-12-02',
        courtId: 2,
        startHour: 18,
        duration: 2,
      );
      expect(conflict, isNull);
    });

    test('ignores cancelled bookings and self when editing', () {
      final list = [
        _sampleBooking(
          id: 1,
          courtId: 1,
          date: '2026-12-02',
          startHour: 18,
          duration: 2,
          status: 'cancelled',
        ),
        _sampleBooking(
          id: 2,
          courtId: 1,
          date: '2026-12-02',
          startHour: 10,
          duration: 2,
          status: 'active',
        ),
      ];

      expect(
        Booking.findConflict(
          existingBookings: list,
          date: '2026-12-02',
          courtId: 1,
          startHour: 18,
          duration: 2,
        ),
        isNull,
      );

      expect(
        Booking.findConflict(
          existingBookings: list,
          date: '2026-12-02',
          courtId: 1,
          startHour: 10,
          duration: 2,
          excludeBookingId: 2,
        ),
        isNull,
      );
    });
  });

  group('DP, Remaining Balance & Payment Status', () {
    test('calculates total, remaining, and Lunas status when dp >= total', () {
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
      // Overpayment still caps remaining at 0 and derives Lunas
      expect(
        Booking.calculateRemaining(totalAmount: total, dpAmount: 200000),
        0,
      );
      expect(
        Booking.derivePaymentStatus(totalAmount: total, dpAmount: 200000),
        PaymentStatus.lunas,
      );
    });

    test('calculates DP status when 0 < dp < total', () {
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

    test('calculates Belum Bayar status when dp == 0', () {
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
  });

  group('Phone Normalization', () {
    test('normalizes Indonesian phone formats to 628xxx', () {
      expect(PhoneFormatter.normalize('0812-3456-7890'), '6281234567890');
      expect(PhoneFormatter.normalize('+62 812 3456 7890'), '6281234567890');
      expect(PhoneFormatter.normalize('81234567890'), '6281234567890');
    });
  });
}
