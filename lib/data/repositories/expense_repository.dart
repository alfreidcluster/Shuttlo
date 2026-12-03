import '../../core/utils/date_formatter.dart';
import '../database/app_database.dart';
import '../models/expense.dart';

class ExpenseRepository {
  ExpenseRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<Expense>> getExpensesForMonth(String monthKey) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'expenses',
      where: 'date LIKE ?',
      whereArgs: ['$monthKey%'],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Expense.fromMap).toList();
  }

  Future<int> getTotalExpenseForMonth(String monthKey) async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS total FROM expenses WHERE date LIKE ?',
      ['$monthKey%'],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<Map<String, int>> getDailyExpenseSeries(
    DateTime endDate,
    int days,
  ) async {
    final startDate = endDate.subtract(Duration(days: days - 1));
    final startKey = AppDateFormatter.toDateKey(startDate);
    final endKey = AppDateFormatter.toDateKey(endDate);
    final db = await _appDatabase.database;
    final rows = await db.rawQuery(
      'SELECT date, COALESCE(SUM(amount), 0) AS total FROM expenses WHERE date >= ? AND date <= ? GROUP BY date',
      [startKey, endKey],
    );
    return {
      for (final r in rows)
        r['date'] as String: (r['total'] as num?)?.toInt() ?? 0,
    };
  }

  Future<Expense> addExpense({
    required String category,
    required int amount,
    required String date,
    required String description,
  }) async {
    final db = await _appDatabase.database;
    final nowIso = DateTime.now().toIso8601String();
    final map = <String, dynamic>{
      'category': category,
      'amount': amount,
      'date': date,
      'description': description.trim(),
      'created_at': nowIso,
    };
    final id = await db.insert('expenses', map);
    return Expense.fromMap({...map, 'id': id});
  }

  Future<void> deleteExpense(int id) async {
    final db = await _appDatabase.database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }
}
