import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// One previously opened car card, saved for read-only access during
/// a confirmed authenticated session when the API is temporarily unavailable.
class CachedCarSnapshot {
  final int userId;
  final int carId;
  final Map<String, dynamic> carJson;
  final List<Map<String, dynamic>> maintenanceJson;
  final DateTime updatedAt;

  const CachedCarSnapshot({
    required this.userId,
    required this.carId,
    required this.carJson,
    required this.maintenanceJson,
    required this.updatedAt,
  });

  factory CachedCarSnapshot.fromRow(Map<String, Object?> row) {
    final decodedCar = jsonDecode(row['car_json'] as String);
    final decodedMaintenance = jsonDecode(row['maintenance_json'] as String);

    if (decodedCar is! Map || decodedMaintenance is! List) {
      throw const FormatException('Повреждён локальный снимок автомобиля.');
    }

    return CachedCarSnapshot(
      userId: (row['user_id'] as num).toInt(),
      carId: (row['car_id'] as num).toInt(),
      carJson: Map<String, dynamic>.from(decodedCar),
      maintenanceJson: decodedMaintenance
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList(),
      updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
    );
  }
}

class CarSnapshotStore {
  CarSnapshotStore._();

  static final CarSnapshotStore instance = CarSnapshotStore._();

  Database? _database;
  Future<Database>? _openingDatabase;

  Future<Database> get _db async {
    final current = _database;
    if (current != null) return current;

    _openingDatabase ??= _openDatabase();
    final opened = await _openingDatabase!;
    _database = opened;
    return opened;
  }

  Future<Database> _openDatabase() async {
    final databaseDirectory = await getDatabasesPath();
    final databasePath = path.join(
      databaseDirectory,
      'autopomoshnik_local.db',
    );

    return openDatabase(
      databasePath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE car_card_snapshots (
            user_id INTEGER NOT NULL,
            car_id INTEGER NOT NULL,
            car_json TEXT NOT NULL,
            maintenance_json TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            PRIMARY KEY (user_id, car_id)
          )
        ''');
        await db.execute(
          'CREATE INDEX ix_car_card_snapshots_user '
          'ON car_card_snapshots(user_id)',
        );
      },
    );
  }

  Future<void> save({
    required int userId,
    required int carId,
    required Map<String, dynamic> carJson,
    required List<Map<String, dynamic>> maintenanceJson,
  }) async {
    final db = await _db;
    await db.insert(
      'car_card_snapshots',
      {
        'user_id': userId,
        'car_id': carId,
        'car_json': jsonEncode(carJson),
        'maintenance_json': jsonEncode(maintenanceJson),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<CachedCarSnapshot?> getForCar({
    required int userId,
    required int carId,
  }) async {
    final db = await _db;
    final rows = await db.query(
      'car_card_snapshots',
      where: 'user_id = ? AND car_id = ?',
      whereArgs: [userId, carId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CachedCarSnapshot.fromRow(rows.first);
  }

  Future<List<CachedCarSnapshot>> listForUser(int userId) async {
    final db = await _db;
    final rows = await db.query(
      'car_card_snapshots',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'updated_at DESC, car_id ASC',
    );
    return rows.map(CachedCarSnapshot.fromRow).toList();
  }

  Future<void> deleteForCar({
    required int userId,
    required int carId,
  }) async {
    final db = await _db;
    await db.delete(
      'car_card_snapshots',
      where: 'user_id = ? AND car_id = ?',
      whereArgs: [userId, carId],
    );
  }

  Future<void> clearAll() async {
    final db = await _db;
    await db.delete('car_card_snapshots');
  }
}
