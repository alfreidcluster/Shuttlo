import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import '../models/court.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  static const int schemaVersion = 2;
  static const int defaultHourlyRate = 80000;
  static const String defaultHallName = 'GOR Badminton Shuttlo';
  static const String defaultPaymentInfo = '';
  static const int defaultOpenHour = 7;
  static const int defaultCloseHour = 22;
  static const int defaultCourtCount = 2;

  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
    }
    final path = kIsWeb
        ? 'shuttlo.db'
        : p.join(await getDatabasesPath(), 'shuttlo.db');
    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: (db, version) async {
        await _createTables(db);
        await _seedInitialData(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _upgradeToV2(db);
        }
      },
      onOpen: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE courts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        hourly_rate INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL UNIQUE,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE bookings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        receipt_code TEXT NOT NULL UNIQUE,
        court_id INTEGER NOT NULL,
        customer_id INTEGER,
        customer_name TEXT NOT NULL,
        customer_phone TEXT NOT NULL,
        date TEXT NOT NULL,
        start_hour INTEGER NOT NULL,
        duration INTEGER NOT NULL,
        end_hour INTEGER NOT NULL,
        hourly_rate INTEGER NOT NULL,
        total_amount INTEGER NOT NULL,
        dp_amount INTEGER NOT NULL DEFAULT 0,
        remaining_amount INTEGER NOT NULL,
        payment_status TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (court_id) REFERENCES courts(id),
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_bookings_date_court
      ON bookings (date, court_id, start_hour, end_hour)
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount INTEGER NOT NULL,
        date TEXT NOT NULL,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _seedInitialData(Database db) async {
    for (var i = 1; i <= defaultCourtCount; i++) {
      await db.insert('courts', {
        'id': i,
        'name': 'Lapangan $i',
        'hourly_rate': null,
        'is_active': 1,
        'sort_order': i,
      });
    }

    await db.insert('app_settings', {
      'key': 'default_hourly_rate',
      'value': defaultHourlyRate.toString(),
    });
    await db.insert('app_settings', {
      'key': 'hall_name',
      'value': defaultHallName,
    });
    await db.insert('app_settings', {
      'key': 'payment_info',
      'value': defaultPaymentInfo,
    });
    await db.insert('app_settings', {
      'key': 'open_hour',
      'value': defaultOpenHour.toString(),
    });
    await db.insert('app_settings', {
      'key': 'close_hour',
      'value': defaultCloseHour.toString(),
    });
  }

  Future<void> _upgradeToV2(Database db) async {
    await db.execute('''
      CREATE TABLE courts_new (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        hourly_rate INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    final rateRows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['default_hourly_rate'],
      limit: 1,
    );
    final oldDefaultRate = rateRows.isNotEmpty
        ? (int.tryParse(rateRows.first['value'] as String) ?? defaultHourlyRate)
        : defaultHourlyRate;

    final existingCourts = await db.query('courts', orderBy: 'id ASC');
    for (final row in existingCourts) {
      final id = (row['id'] as num).toInt();
      final rate = (row['hourly_rate'] as num?)?.toInt();
      await db.insert('courts_new', {
        'id': id,
        'name': row['name'],
        'hourly_rate': (rate == oldDefaultRate) ? null : rate,
        'is_active': (row['is_active'] as num?)?.toInt() ?? 1,
        'sort_order': id,
      });
    }

    await db.execute('DROP TABLE courts');
    await db.execute('ALTER TABLE courts_new RENAME TO courts');

    await db.insert(
      'app_settings',
      {'key': 'open_hour', 'value': defaultOpenHour.toString()},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await db.insert(
      'app_settings',
      {'key': 'close_hour', 'value': defaultCloseHour.toString()},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<List<Court>> getCourts({bool activeOnly = false}) async {
    final db = await database;
    final rows = await db.query(
      'courts',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(Court.fromMap).toList();
  }

  Future<Map<int, int>> getBookingCountsByCourt() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT court_id, COUNT(*) AS cnt FROM bookings GROUP BY court_id',
    );
    return {
      for (final r in rows)
        (r['court_id'] as num).toInt(): (r['cnt'] as num).toInt(),
    };
  }

  Future<Court> addCourt({required String name, int? hourlyRate}) async {
    final db = await database;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Nama lapangan wajib diisi.');
    }
    return db.transaction((txn) async {
      final maxRows = await txn.rawQuery(
        'SELECT COALESCE(MAX(sort_order), 0) AS max_order FROM courts',
      );
      final nextOrder =
          ((maxRows.first['max_order'] as num?)?.toInt() ?? 0) + 1;
      final data = <String, dynamic>{
        'name': cleanName,
        'hourly_rate': hourlyRate,
        'is_active': 1,
        'sort_order': nextOrder,
      };
      final id = await txn.insert('courts', data);
      return Court.fromMap({...data, 'id': id});
    });
  }

  Future<void> updateCourt({
    required int id,
    required String name,
    int? hourlyRate,
  }) async {
    final db = await database;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError('Nama lapangan wajib diisi.');
    }
    await db.update(
      'courts',
      {'name': cleanName, 'hourly_rate': hourlyRate},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> setCourtActive({
    required int id,
    required bool isActive,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      if (!isActive) {
        final target = await txn.query(
          'courts',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        final wasActive = target.isNotEmpty &&
            ((target.first['is_active'] as num?)?.toInt() ?? 1) == 1;
        if (wasActive) {
          final activeRows = await txn.rawQuery(
            'SELECT COUNT(*) AS cnt FROM courts WHERE is_active = 1',
          );
          final activeCount = (activeRows.first['cnt'] as num?)?.toInt() ?? 0;
          if (activeCount <= 1) {
            throw StateError('Minimal harus ada 1 lapangan aktif.');
          }
        }
      }
      await txn.update(
        'courts',
        {'is_active': isActive ? 1 : 0},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> deleteCourt(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      final target = await txn.query(
        'courts',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (target.isEmpty) return;

      final wasActive =
          ((target.first['is_active'] as num?)?.toInt() ?? 1) == 1;
      if (wasActive) {
        final activeRows = await txn.rawQuery(
          'SELECT COUNT(*) AS cnt FROM courts WHERE is_active = 1',
        );
        final activeCount = (activeRows.first['cnt'] as num?)?.toInt() ?? 0;
        if (activeCount <= 1) {
          throw StateError('Minimal harus ada 1 lapangan aktif.');
        }
      }

      final bookingRows = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt FROM bookings WHERE court_id = ?',
        [id],
      );
      final bookingCount = (bookingRows.first['cnt'] as num?)?.toInt() ?? 0;
      if (bookingCount > 0) {
        throw StateError(
          'Lapangan dengan riwayat booking tidak bisa dihapus permanen. Nonaktifkan saja.',
        );
      }

      await txn.delete('courts', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<({int openHour, int closeHour})> getOperatingHours() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'key IN (?, ?)',
      whereArgs: ['open_hour', 'close_hour'],
    );
    var openHour = defaultOpenHour;
    var closeHour = defaultCloseHour;
    for (final row in rows) {
      final key = row['key'] as String?;
      final parsed = int.tryParse((row['value'] as String?) ?? '');
      if (parsed == null) continue;
      if (key == 'open_hour' && parsed >= 0 && parsed <= 23) {
        openHour = parsed;
      } else if (key == 'close_hour' && parsed >= 1 && parsed <= 24) {
        closeHour = parsed;
      }
    }
    if (closeHour <= openHour) {
      openHour = defaultOpenHour;
      closeHour = defaultCloseHour;
    }
    return (openHour: openHour, closeHour: closeHour);
  }

  Future<void> setOperatingHours({
    required int openHour,
    required int closeHour,
  }) async {
    if (openHour < 0 || openHour > 23 || closeHour < 1 || closeHour > 24) {
      throw ArgumentError('Jam operasional di luar batas valid.');
    }
    if (closeHour <= openHour) {
      throw ArgumentError('Jam tutup harus lebih besar dari jam buka.');
    }
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'app_settings',
        {'key': 'open_hour', 'value': openHour.toString()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'app_settings',
        {'key': 'close_hour', 'value': closeHour.toString()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<int> getDefaultHourlyRate() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['default_hourly_rate'],
      limit: 1,
    );
    if (rows.isEmpty) return defaultHourlyRate;
    return int.tryParse(rows.first['value'] as String) ?? defaultHourlyRate;
  }

  Future<void> setDefaultHourlyRate(int rate) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'key': 'default_hourly_rate', 'value': rate.toString()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<({String hallName, String paymentInfo})> getHallProfile() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'key IN (?, ?)',
      whereArgs: ['hall_name', 'payment_info'],
    );
    var hallName = defaultHallName;
    var paymentInfo = defaultPaymentInfo;
    for (final row in rows) {
      final key = row['key'] as String?;
      final value = (row['value'] as String?) ?? '';
      if (key == 'hall_name' && value.trim().isNotEmpty) {
        hallName = value.trim();
      } else if (key == 'payment_info') {
        paymentInfo = value.trim();
      }
    }
    return (hallName: hallName, paymentInfo: paymentInfo);
  }

  Future<void> setHallProfile({
    required String hallName,
    required String paymentInfo,
  }) async {
    final db = await database;
    final cleanName =
        hallName.trim().isEmpty ? defaultHallName : hallName.trim();
    final cleanPayment = paymentInfo.trim();
    await db.transaction((txn) async {
      await txn.insert(
        'app_settings',
        {'key': 'hall_name', 'value': cleanName},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'app_settings',
        {'key': 'payment_info', 'value': cleanPayment},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> clearAllBusinessData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('bookings');
      await txn.delete('expenses');
      await txn.delete('customers');
    });
  }
}
