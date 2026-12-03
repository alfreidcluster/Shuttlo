class Court {
  const Court({
    required this.id,
    required this.name,
    this.hourlyRate,
    this.isActive = true,
    required this.sortOrder,
  });

  final int id;
  final String name;
  final int? hourlyRate;
  final bool isActive;
  final int sortOrder;

  int effectiveRate(int defaultHourlyRate) => hourlyRate ?? defaultHourlyRate;

  String get shortLabel {
    final trimmed = name.trim();
    if (trimmed.toLowerCase().startsWith('lapangan ')) {
      final suffix = trimmed.substring('lapangan '.length).trim();
      if (suffix.isNotEmpty) return 'Lap $suffix';
    }
    return trimmed;
  }

  Court copyWith({
    int? id,
    String? name,
    int? hourlyRate,
    bool clearHourlyRate = false,
    bool? isActive,
    int? sortOrder,
  }) {
    return Court(
      id: id ?? this.id,
      name: name ?? this.name,
      hourlyRate: clearHourlyRate ? null : (hourlyRate ?? this.hourlyRate),
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory Court.fromMap(Map<String, dynamic> map) {
    final id = (map['id'] as num).toInt();
    return Court(
      id: id,
      name: (map['name'] as String?) ?? 'Lapangan $id',
      hourlyRate: (map['hourly_rate'] as num?)?.toInt(),
      isActive: ((map['is_active'] as num?)?.toInt() ?? 1) == 1,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? id,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'hourly_rate': hourlyRate,
      'is_active': isActive ? 1 : 0,
      'sort_order': sortOrder,
    };
  }
}
