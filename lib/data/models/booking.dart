import 'dart:math' as math;
import '../../core/utils/date_formatter.dart';
import '../../core/widgets/status_badge.dart';

enum BookingTimeStatus {
  upcoming,
  active,
  completed,
}

class Booking {
  const Booking({
    this.id,
    required this.receiptCode,
    required this.courtId,
    this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.date,
    required this.startHour,
    required this.duration,
    required this.endHour,
    required this.hourlyRate,
    required this.totalAmount,
    required this.dpAmount,
    required this.remainingAmount,
    required this.paymentStatus,
    this.status = 'active',
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String receiptCode;
  final int courtId;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final String date; // YYYY-MM-DD
  final int startHour; // 0..23
  final int duration; // >= 1
  final int endHour; // startHour + duration (<= 24)
  final int hourlyRate;
  final int totalAmount;
  final int dpAmount;
  final int remainingAmount;
  final PaymentStatus paymentStatus;
  final String status; // 'active' | 'cancelled'
  final String? notes;
  final String createdAt;
  final String updatedAt;

  bool get isCancelled => status == 'cancelled';
  bool get isPaidOff => paymentStatus == PaymentStatus.lunas;

  DateTime get startDateTime {
    final baseDate = AppDateFormatter.parseDateKey(date);
    return DateTime(baseDate.year, baseDate.month, baseDate.day, startHour);
  }

  DateTime get endDateTime {
    final baseDate = AppDateFormatter.parseDateKey(date);
    return DateTime(baseDate.year, baseDate.month, baseDate.day, endHour);
  }

  /// Returns true only when [now] is within `[startDateTime, endDateTime)`
  /// and the booking has not been cancelled.
  bool isActiveAt(DateTime now) {
    if (isCancelled) return false;
    return !now.isBefore(startDateTime) && now.isBefore(endDateTime);
  }

  /// Returns true when [now] is at or after [endDateTime] (and not cancelled).
  bool isCompletedAt(DateTime now) {
    if (isCancelled) return false;
    return !now.isBefore(endDateTime);
  }

  /// Returns true when [now] is strictly before [startDateTime] (and not cancelled).
  bool isUpcomingAt(DateTime now) {
    if (isCancelled) return false;
    return now.isBefore(startDateTime);
  }

  BookingTimeStatus timeStatusAt(DateTime now) {
    if (isActiveAt(now)) return BookingTimeStatus.active;
    if (isCompletedAt(now)) return BookingTimeStatus.completed;
    return BookingTimeStatus.upcoming;
  }

  static int calculateTotal({
    required int duration,
    required int hourlyRate,
  }) =>
      duration * hourlyRate;

  static int calculateRemaining({
    required int totalAmount,
    required int dpAmount,
  }) =>
      math.max(0, totalAmount - dpAmount);

  static PaymentStatus derivePaymentStatus({
    required int totalAmount,
    required int dpAmount,
  }) {
    if (dpAmount >= totalAmount && totalAmount > 0) {
      return PaymentStatus.lunas;
    }
    if (dpAmount > 0) {
      return PaymentStatus.dp;
    }
    return PaymentStatus.belumBayar;
  }

  /// Returns true when two bookings overlap on the same date & court
  /// (excluding cancelled bookings).
  static bool overlaps({
    required Booking existing,
    required String date,
    required int courtId,
    required int startHour,
    required int endHour,
    int? excludeBookingId,
  }) {
    if (existing.isCancelled) return false;
    if (excludeBookingId != null && existing.id == excludeBookingId) {
      return false;
    }
    if (existing.date != date || existing.courtId != courtId) return false;
    return existing.startHour < endHour && existing.endHour > startHour;
  }

  static Booking? findConflict({
    required Iterable<Booking> existingBookings,
    required String date,
    required int courtId,
    required int startHour,
    required int duration,
    int? excludeBookingId,
  }) {
    final endHour = startHour + duration;
    for (final existing in existingBookings) {
      if (overlaps(
        existing: existing,
        date: date,
        courtId: courtId,
        startHour: startHour,
        endHour: endHour,
        excludeBookingId: excludeBookingId,
      )) {
        return existing;
      }
    }
    return null;
  }

  Booking copyWith({
    int? id,
    String? receiptCode,
    int? courtId,
    int? customerId,
    String? customerName,
    String? customerPhone,
    String? date,
    int? startHour,
    int? duration,
    int? endHour,
    int? hourlyRate,
    int? totalAmount,
    int? dpAmount,
    int? remainingAmount,
    PaymentStatus? paymentStatus,
    String? status,
    String? notes,
    bool clearNotes = false,
    String? createdAt,
    String? updatedAt,
  }) {
    return Booking(
      id: id ?? this.id,
      receiptCode: receiptCode ?? this.receiptCode,
      courtId: courtId ?? this.courtId,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      date: date ?? this.date,
      startHour: startHour ?? this.startHour,
      duration: duration ?? this.duration,
      endHour: endHour ?? this.endHour,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      totalAmount: totalAmount ?? this.totalAmount,
      dpAmount: dpAmount ?? this.dpAmount,
      remainingAmount: remainingAmount ?? this.remainingAmount,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      status: status ?? this.status,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Booking.fromMap(Map<String, dynamic> map) {
    final total = (map['total_amount'] as num).toInt();
    final dp = (map['dp_amount'] as num).toInt();
    return Booking(
      id: (map['id'] as num?)?.toInt(),
      receiptCode: map['receipt_code'] as String,
      courtId: (map['court_id'] as num).toInt(),
      customerId: (map['customer_id'] as num?)?.toInt(),
      customerName: map['customer_name'] as String,
      customerPhone: map['customer_phone'] as String,
      date: map['date'] as String,
      startHour: (map['start_hour'] as num).toInt(),
      duration: (map['duration'] as num).toInt(),
      endHour: (map['end_hour'] as num).toInt(),
      hourlyRate: (map['hourly_rate'] as num).toInt(),
      totalAmount: total,
      dpAmount: dp,
      remainingAmount: (map['remaining_amount'] as num?)?.toInt() ??
          calculateRemaining(totalAmount: total, dpAmount: dp),
      paymentStatus: PaymentStatus.fromString(
        map['payment_status'] as String? ??
            derivePaymentStatus(totalAmount: total, dpAmount: dp).label,
      ),
      status: map['status'] as String? ?? 'active',
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'receipt_code': receiptCode,
      'court_id': courtId,
      'customer_id': customerId,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'date': date,
      'start_hour': startHour,
      'duration': duration,
      'end_hour': endHour,
      'hourly_rate': hourlyRate,
      'total_amount': totalAmount,
      'dp_amount': dpAmount,
      'remaining_amount': remainingAmount,
      'payment_status': paymentStatus.label,
      'status': status,
      'notes': notes,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
