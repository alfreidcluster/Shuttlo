abstract final class ExpenseCategories {
  static const List<String> all = [
    'Listrik',
    'Gaji',
    'Perbaikan',
    'Operasional/Kok',
    'Lainnya',
  ];
}

class Expense {
  const Expense({
    this.id,
    required this.category,
    required this.amount,
    required this.date,
    required this.description,
    required this.createdAt,
  });

  final int? id;
  final String category;
  final int amount;
  final String date; // YYYY-MM-DD
  final String description;
  final String createdAt;

  Expense copyWith({
    int? id,
    String? category,
    int? amount,
    String? date,
    String? description,
    String? createdAt,
  }) {
    return Expense(
      id: id ?? this.id,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: (map['id'] as num?)?.toInt(),
      category: map['category'] as String,
      amount: (map['amount'] as num).toInt(),
      date: map['date'] as String,
      description: map['description'] as String,
      createdAt: map['created_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'category': category,
      'amount': amount,
      'date': date,
      'description': description,
      'created_at': createdAt,
    };
  }
}
