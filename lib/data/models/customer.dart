class Customer {
  const Customer({
    this.id,
    required this.name,
    required this.phone,
    this.notes,
    this.bookingCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;
  final String phone; // Stored normalized e.g. 6281234567890
  final String? notes;
  final int bookingCount;
  final String createdAt;
  final String updatedAt;

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? notes,
    int? bookingCount,
    String? createdAt,
    String? updatedAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      bookingCount: bookingCount ?? this.bookingCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Customer.fromMap(Map<String, dynamic> map) {
    return Customer(
      id: (map['id'] as num?)?.toInt(),
      name: map['name'] as String,
      phone: map['phone'] as String,
      notes: map['notes'] as String?,
      bookingCount: (map['booking_count'] as num?)?.toInt() ?? 0,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'phone': phone,
      'notes': notes,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }
}
