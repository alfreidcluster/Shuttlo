import 'package:sqflite/sqflite.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/phone_formatter.dart';
import '../../core/widgets/status_badge.dart';
import '../database/app_database.dart';
import '../models/booking.dart';

class BookingConflictException implements Exception {
  const BookingConflictException(this.message, [this.conflictingBooking]);

  final String message;
  final Booking? conflictingBooking;

  @override
  String toString() => message;
}

class BookingRepository {
  BookingRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<Booking>> getBookingsForDate(String dateKey) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'bookings',
      where: "date = ? AND status != 'cancelled'",
      whereArgs: [dateKey],
      orderBy: 'court_id ASC, start_hour ASC',
    );
    return rows.map(Booking.fromMap).toList();
  }

  Future<List<Booking>> getBookingsForDateAndCourt(
    String dateKey,
    int courtId,
  ) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'bookings',
      where: "date = ? AND court_id = ? AND status != 'cancelled'",
      whereArgs: [dateKey, courtId],
      orderBy: 'start_hour ASC',
    );
    return rows.map(Booking.fromMap).toList();
  }

  Future<List<Booking>> getUnpaidBookings() async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'bookings',
      where: "status != 'cancelled' AND payment_status != ?",
      whereArgs: [PaymentStatus.lunas.label],
      orderBy: 'date ASC, start_hour ASC',
    );
    return rows.map(Booking.fromMap).toList();
  }

  Future<Booking?> checkConflict({
    required String date,
    required int courtId,
    required int startHour,
    required int duration,
    int? excludeBookingId,
  }) async {
    final db = await _appDatabase.database;
    final endHour = startHour + duration;
    final args = <Object?>[date, courtId, endHour, startHour];
    final excludeClause =
        excludeBookingId != null ? ' AND id != ?' : '';
    if (excludeBookingId != null) args.add(excludeBookingId);

    final rows = await db.query(
      'bookings',
      where:
          "date = ? AND court_id = ? AND status != 'cancelled' AND start_hour < ? AND end_hour > ?$excludeClause",
      whereArgs: args,
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Booking.fromMap(rows.first);
  }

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
    final db = await _appDatabase.database;
    final normalizedPhone = PhoneFormatter.normalize(customerPhone);
    final trimmedName = customerName.trim();
    final endHour = startHour + duration;
    final totalAmount =
        Booking.calculateTotal(duration: duration, hourlyRate: hourlyRate);
    final effectiveDp = dpAmount.clamp(0, totalAmount);
    final remaining = Booking.calculateRemaining(
      totalAmount: totalAmount,
      dpAmount: effectiveDp,
    );
    final paymentStatus = Booking.derivePaymentStatus(
      totalAmount: totalAmount,
      dpAmount: effectiveDp,
    );
    final cleanNotes = notes?.trim().isEmpty == true ? null : notes?.trim();
    final nowIso = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      await _assertNoOverlap(
        txn,
        date: date,
        courtId: courtId,
        startHour: startHour,
        endHour: endHour,
      );

      final customerId = await _upsertCustomerInTxn(
        txn,
        name: trimmedName,
        phone: normalizedPhone,
        nowIso: nowIso,
      );

      final receiptCode = await _generateReceiptCodeInTxn(txn);

      final bookingMap = <String, dynamic>{
        'receipt_code': receiptCode,
        'court_id': courtId,
        'customer_id': customerId,
        'customer_name': trimmedName,
        'customer_phone': normalizedPhone,
        'date': date,
        'start_hour': startHour,
        'duration': duration,
        'end_hour': endHour,
        'hourly_rate': hourlyRate,
        'total_amount': totalAmount,
        'dp_amount': effectiveDp,
        'remaining_amount': remaining,
        'payment_status': paymentStatus.label,
        'status': 'active',
        'notes': cleanNotes,
        'created_at': nowIso,
        'updated_at': nowIso,
      };

      final id = await txn.insert('bookings', bookingMap);
      return Booking.fromMap({...bookingMap, 'id': id});
    });
  }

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
    final db = await _appDatabase.database;
    final normalizedPhone = PhoneFormatter.normalize(customerPhone);
    final trimmedName = customerName.trim();
    final endHour = startHour + duration;
    final totalAmount =
        Booking.calculateTotal(duration: duration, hourlyRate: hourlyRate);
    final effectiveDp = dpAmount.clamp(0, totalAmount);
    final remaining = Booking.calculateRemaining(
      totalAmount: totalAmount,
      dpAmount: effectiveDp,
    );
    final paymentStatus = Booking.derivePaymentStatus(
      totalAmount: totalAmount,
      dpAmount: effectiveDp,
    );
    final cleanNotes = notes?.trim().isEmpty == true ? null : notes?.trim();
    final nowIso = DateTime.now().toIso8601String();

    return db.transaction((txn) async {
      await _assertNoOverlap(
        txn,
        date: date,
        courtId: courtId,
        startHour: startHour,
        endHour: endHour,
        excludeBookingId: existing.id,
      );

      final customerId = await _upsertCustomerInTxn(
        txn,
        name: trimmedName,
        phone: normalizedPhone,
        nowIso: nowIso,
      );

      final updated = existing.copyWith(
        courtId: courtId,
        customerId: customerId,
        customerName: trimmedName,
        customerPhone: normalizedPhone,
        date: date,
        startHour: startHour,
        duration: duration,
        endHour: endHour,
        hourlyRate: hourlyRate,
        totalAmount: totalAmount,
        dpAmount: effectiveDp,
        remainingAmount: remaining,
        paymentStatus: paymentStatus,
        notes: cleanNotes,
        clearNotes: cleanNotes == null,
        updatedAt: nowIso,
      );

      await txn.update(
        'bookings',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      return updated;
    });
  }

  Future<Booking> markAsPaid(int bookingId) async {
    final db = await _appDatabase.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'bookings',
        where: 'id = ?',
        whereArgs: [bookingId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Booking tidak ditemukan.');
      }
      final current = Booking.fromMap(rows.first);
      final updated = current.copyWith(
        dpAmount: current.totalAmount,
        remainingAmount: 0,
        paymentStatus: PaymentStatus.lunas,
        updatedAt: DateTime.now().toIso8601String(),
      );
      await txn.update(
        'bookings',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      return updated;
    });
  }

  Future<Booking> addPayment(int bookingId, int addedAmount) async {
    final db = await _appDatabase.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'bookings',
        where: 'id = ?',
        whereArgs: [bookingId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Booking tidak ditemukan.');
      }
      final current = Booking.fromMap(rows.first);
      final newDp = current.dpAmount + addedAmount;
      final cappedDp = newDp > current.totalAmount ? current.totalAmount : newDp;
      final remaining = Booking.calculateRemaining(
        totalAmount: current.totalAmount,
        dpAmount: cappedDp,
      );
      final status = Booking.derivePaymentStatus(
        totalAmount: current.totalAmount,
        dpAmount: cappedDp,
      );
      final updated = current.copyWith(
        dpAmount: cappedDp,
        remainingAmount: remaining,
        paymentStatus: status,
        updatedAt: DateTime.now().toIso8601String(),
      );
      await txn.update(
        'bookings',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      return updated;
    });
  }

  Future<void> cancelBooking(int bookingId) async {
    final db = await _appDatabase.database;
    await db.update(
      'bookings',
      {
        'status': 'cancelled',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [bookingId],
    );
  }

  Future<int> getIncomeForDate(String dateKey) async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      "SELECT COALESCE(SUM(dp_amount), 0) AS total FROM bookings WHERE date = ? AND status != 'cancelled'",
      [dateKey],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<int> getIncomeForMonth(String monthKey) async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      "SELECT COALESCE(SUM(dp_amount), 0) AS total FROM bookings WHERE date LIKE ? AND status != 'cancelled'",
      ['$monthKey%'],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, int>> getDailyIncomeSeries(
    DateTime endDate,
    int days,
  ) async {
    final startDate = endDate.subtract(Duration(days: days - 1));
    final startKey = AppDateFormatter.toDateKey(startDate);
    final endKey = AppDateFormatter.toDateKey(endDate);
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      "SELECT date, COALESCE(SUM(dp_amount), 0) AS total FROM bookings WHERE date >= ? AND date <= ? AND status != 'cancelled' GROUP BY date",
      [startKey, endKey],
    );
    return {
      for (final r in rows)
        r['date'] as String: (r['total'] as num?)?.toInt() ?? 0,
    };
  }

  Future<void> _assertNoOverlap(
    Transaction txn, {
    required String date,
    required int courtId,
    required int startHour,
    required int endHour,
    int? excludeBookingId,
  }) async {
    final args = <Object?>[date, courtId, endHour, startHour];
    final excludeClause =
        excludeBookingId != null ? ' AND id != ?' : '';
    if (excludeBookingId != null) args.add(excludeBookingId);

    final rows = await txn.query(
      'bookings',
      where:
          "date = ? AND court_id = ? AND status != 'cancelled' AND start_hour < ? AND end_hour > ?$excludeClause",
      whereArgs: args,
      limit: 1,
    );

    if (rows.isNotEmpty) {
      final conflict = Booking.fromMap(rows.first);
      final courtRows = await txn.query(
        'courts',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [conflict.courtId],
        limit: 1,
      );
      final courtName = courtRows.isNotEmpty
          ? (courtRows.first['name'] as String? ??
              'Lapangan ${conflict.courtId}')
          : 'Lapangan ${conflict.courtId}';
      final timeRange = AppDateFormatter.formatHourRange(
        conflict.startHour,
        conflict.endHour,
      );
      throw BookingConflictException(
        'Jadwal bentrok! $courtName sudah dipesan oleh ${conflict.customerName} ($timeRange).',
        conflict,
      );
    }
  }

  Future<int?> _upsertCustomerInTxn(
    Transaction txn, {
    required String name,
    required String phone,
    required String nowIso,
  }) async {
    if (phone.isEmpty) return null;
    final existing = await txn.query(
      'customers',
      where: 'phone = ?',
      whereArgs: [phone],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final id = (existing.first['id'] as num).toInt();
      if (name.isNotEmpty) {
        await txn.update(
          'customers',
          {'name': name, 'updated_at': nowIso},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      return id;
    }

    return txn.insert('customers', {
      'name': name,
      'phone': phone,
      'notes': null,
      'created_at': nowIso,
      'updated_at': nowIso,
    });
  }

  Future<String> _generateReceiptCodeInTxn(Transaction txn) async {
    final rows = await txn.rawQuery('SELECT receipt_code FROM bookings');
    var maxNum = 1000;
    for (final row in rows) {
      final code = row['receipt_code'] as String? ?? '';
      final match = RegExp(r'#SH-(\d+)').firstMatch(code);
      if (match != null) {
        final numVal = int.tryParse(match.group(1)!) ?? 1000;
        if (numVal > maxNum) maxNum = numVal;
      }
    }
    return '#SH-${maxNum + 1}';
  }
}
