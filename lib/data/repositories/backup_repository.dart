import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';

class BackupRepository {
  BackupRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Map<String, dynamic> buildBackupPayload({
    required List<Map<String, dynamic>> courts,
    required List<Map<String, dynamic>> customers,
    required List<Map<String, dynamic>> bookings,
    required List<Map<String, dynamic>> expenses,
    List<Map<String, dynamic>> settings = const [],
    DateTime? exportedAt,
  }) {
    return <String, dynamic>{
      'metadata': {
        'app': 'shuttlo',
        'schema_version': AppDatabase.schemaVersion,
        'exported_at': (exportedAt ?? DateTime.now()).toIso8601String(),
      },
      'courts': courts,
      'customers': customers,
      'bookings': bookings,
      'expenses': expenses,
      'app_settings': settings,
    };
  }

  String encodeBackupJson(Map<String, dynamic> payload) {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(payload);
  }

  String buildBackupFileName([DateTime? now]) {
    final stamp = DateFormat('yyyyMMdd-HHmm').format(now ?? DateTime.now());
    return 'shuttlo-backup-$stamp.json';
  }

  Future<({String fileName, String jsonString})> exportBackupJson() async {
    final db = await _appDatabase.database;
    final courts = await db.query('courts', orderBy: 'sort_order ASC, id ASC');
    final customers = await db.query('customers', orderBy: 'id ASC');
    final bookings = await db.query('bookings', orderBy: 'id ASC');
    final expenses = await db.query('expenses', orderBy: 'id ASC');
    final settings = await db.query('app_settings');

    final payload = buildBackupPayload(
      courts: courts,
      customers: customers,
      bookings: bookings,
      expenses: expenses,
      settings: settings,
    );

    return (
      fileName: buildBackupFileName(),
      jsonString: encodeBackupJson(payload),
    );
  }

  Map<String, dynamic> validateBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format file JSON tidak valid.');
    }

    final metadata = decoded['metadata'];
    if (metadata is! Map<String, dynamic> ||
        metadata['schema_version'] == null) {
      throw const FormatException(
        'Metadata cadangan tidak ditemukan atau rusak.',
      );
    }

    final schemaVersion = (metadata['schema_version'] as num?)?.toInt() ?? 0;
    if (schemaVersion <= 0 || schemaVersion > AppDatabase.schemaVersion) {
      throw FormatException(
        'Versi skema ($schemaVersion) tidak kompatibel dengan aplikasi ini.',
      );
    }

    for (final key in ['courts', 'customers', 'bookings', 'expenses']) {
      if (decoded[key] is! List) {
        throw FormatException('Bagian "$key" tidak ditemukan pada file cadangan.');
      }
    }

    return decoded;
  }

  Future<void> restoreFromBackup(Map<String, dynamic> data) async {
    final db = await _appDatabase.database;
    final courts = (data['courts'] as List).cast<Map<String, dynamic>>();
    final customers = (data['customers'] as List).cast<Map<String, dynamic>>();
    final bookings = (data['bookings'] as List).cast<Map<String, dynamic>>();
    final expenses = (data['expenses'] as List).cast<Map<String, dynamic>>();
    final settings = data['app_settings'] is List
        ? (data['app_settings'] as List).cast<Map<String, dynamic>>()
        : <Map<String, dynamic>>[];

    await db.transaction((txn) async {
      await txn.delete('bookings');
      await txn.delete('expenses');
      await txn.delete('customers');
      await txn.delete('courts');
      if (settings.isNotEmpty) {
        await txn.delete('app_settings');
      }

      if (courts.isEmpty) {
        for (var i = 1; i <= AppDatabase.defaultCourtCount; i++) {
          await txn.insert('courts', {
            'id': i,
            'name': 'Lapangan $i',
            'hourly_rate': null,
            'is_active': 1,
            'sort_order': i,
          });
        }
      } else {
        for (final court in courts) {
          final id = (court['id'] as num).toInt();
          await txn.insert('courts', {
            'id': id,
            'name': (court['name'] as String?) ?? 'Lapangan $id',
            'hourly_rate': (court['hourly_rate'] as num?)?.toInt(),
            'is_active': (court['is_active'] as num?)?.toInt() ?? 1,
            'sort_order': (court['sort_order'] as num?)?.toInt() ?? id,
          });
        }
      }

      for (final customer in customers) {
        await txn.insert('customers', Map<String, dynamic>.from(customer));
      }

      for (final booking in bookings) {
        await txn.insert('bookings', Map<String, dynamic>.from(booking));
      }

      for (final expense in expenses) {
        await txn.insert('expenses', Map<String, dynamic>.from(expense));
      }

      for (final setting in settings) {
        await txn.insert('app_settings', Map<String, dynamic>.from(setting));
      }

      await txn.insert(
        'app_settings',
        {
          'key': 'open_hour',
          'value': AppDatabase.defaultOpenHour.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await txn.insert(
        'app_settings',
        {
          'key': 'close_hour',
          'value': AppDatabase.defaultCloseHour.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }
}
