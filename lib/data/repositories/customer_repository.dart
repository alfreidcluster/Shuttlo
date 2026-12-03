import '../../core/utils/phone_formatter.dart';
import '../database/app_database.dart';
import '../models/customer.dart';

class CustomerRepository {
  CustomerRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<Customer>> getCustomers({String query = ''}) async {
    final db = await _appDatabase.database;
    final trimmed = query.trim();
    final whereClause = trimmed.isEmpty
        ? ''
        : 'WHERE c.name LIKE ? OR c.phone LIKE ?';
    final args = trimmed.isEmpty
        ? <Object?>[]
        : <Object?>['%$trimmed%', '%$trimmed%'];

    final rows = await db.rawQuery('''
      SELECT c.*, COUNT(b.id) AS booking_count
      FROM customers c
      LEFT JOIN bookings b
        ON (b.customer_id = c.id OR b.customer_phone = c.phone)
        AND b.status != 'cancelled'
      $whereClause
      GROUP BY c.id
      ORDER BY c.name COLLATE NOCASE ASC
    ''', args);

    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer> upsertCustomer({
    int? id,
    required String name,
    required String phone,
    String? notes,
  }) async {
    final db = await _appDatabase.database;
    final normalized = PhoneFormatter.normalize(phone);
    final trimmedName = name.trim();
    final trimmedNotes = notes?.trim().isEmpty == true ? null : notes?.trim();
    final nowIso = DateTime.now().toIso8601String();

    if (id != null) {
      final conflict = await db.query(
        'customers',
        columns: ['id'],
        where: 'phone = ? AND id != ?',
        whereArgs: [normalized, id],
        limit: 1,
      );
      if (conflict.isNotEmpty) {
        throw StateError('Nomor WhatsApp sudah terdaftar pada pelanggan lain.');
      }
      await db.update(
        'customers',
        {
          'name': trimmedName,
          'phone': normalized,
          'notes': trimmedNotes,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      return Customer(
        id: id,
        name: trimmedName,
        phone: normalized,
        notes: trimmedNotes,
        createdAt: nowIso,
        updatedAt: nowIso,
      );
    }

    final existing = await db.query(
      'customers',
      where: 'phone = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final existingId = (existing.first['id'] as num).toInt();
      await db.update(
        'customers',
        {
          'name': trimmedName,
          'notes': trimmedNotes ?? existing.first['notes'],
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [existingId],
      );
      return Customer.fromMap({
        ...existing.first,
        'name': trimmedName,
        'notes': trimmedNotes ?? existing.first['notes'],
        'updated_at': nowIso,
      });
    }

    final newId = await db.insert('customers', {
      'name': trimmedName,
      'phone': normalized,
      'notes': trimmedNotes,
      'created_at': nowIso,
      'updated_at': nowIso,
    });

    return Customer(
      id: newId,
      name: trimmedName,
      phone: normalized,
      notes: trimmedNotes,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
  }

  Future<void> deleteCustomer(int id) async {
    final db = await _appDatabase.database;
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }
}
