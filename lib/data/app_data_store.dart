import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/media_item.dart';

abstract class AppDataStore {
  Future<void> initialize();
  Future<List<MediaItem>> loadItems();
  Future<void> saveItems(List<MediaItem> items);
  Future<List<Map<String, dynamic>>> loadLists();
  Future<void> saveLists(List<Map<String, dynamic>> lists);
}

class SqliteAppDataStore implements AppDataStore {
  SqliteAppDataStore({DatabaseFactory? databaseFactory, String? databasePath})
      : _databaseFactory = databaseFactory ?? databaseFactoryDefault,
        _databasePath = databasePath;

  final DatabaseFactory _databaseFactory;
  final String? _databasePath;
  Database? _database;
  static const databaseName = 'cinetrack.db';
  static const databaseVersion = 1;
  static const _itemsKey = 'cinetrack.media_items.v1';
  static const _listsKey = 'cinetrack.user_lists.v1';

  Future<Database> get _db async {
    final existing = _database;
    if (existing != null) return existing;
    final root = _databasePath ?? path.join(await getDatabasesPath(), databaseName);
    final db = await _databaseFactory.openDatabase(
      root,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onCreate: (database, version) async {
          await database.execute('CREATE TABLE media_items (id TEXT PRIMARY KEY NOT NULL, data TEXT NOT NULL)');
          await database.execute('CREATE TABLE user_lists (id TEXT PRIMARY KEY NOT NULL, data TEXT NOT NULL)');
          await database.execute('CREATE TABLE metadata (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)');
        },
      ),
    );
    _database = db;
    return db;
  }

  @override
  Future<void> initialize() async {
    final db = await _db;
    final prefs = await SharedPreferences.getInstance();
    final migrated = await db.query('metadata', where: 'key = ?', whereArgs: ['legacy_shared_preferences_migrated'], limit: 1);
    if (migrated.isNotEmpty) return;
    final legacyItems = prefs.getString(_itemsKey);
    final legacyLists = prefs.getString(_listsKey);
    await db.transaction((txn) async {
      final itemCount = Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM media_items')) ?? 0;
      if (itemCount == 0 && legacyItems != null) {
        final decoded = jsonDecode(legacyItems);
        if (decoded is List) {
          for (final value in decoded.whereType<Map>()) {
            final item = MediaItem.fromJson(Map<String, dynamic>.from(value));
            await txn.insert('media_items', {'id': item.id, 'data': jsonEncode(item.toJson())}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      final listCount = Sqflite.firstIntValue(await txn.rawQuery('SELECT COUNT(*) FROM user_lists')) ?? 0;
      if (listCount == 0 && legacyLists != null) {
        final decoded = jsonDecode(legacyLists);
        if (decoded is List) {
          for (final value in decoded.whereType<Map>()) {
            final row = Map<String, dynamic>.from(value);
            final id = row['id'];
            if (id is String) await txn.insert('user_lists', {'id': id, 'data': jsonEncode(row)}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      await txn.insert('metadata', {'key': 'legacy_shared_preferences_migrated', 'value': DateTime.now().toUtc().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    if (legacyItems != null) await prefs.remove(_itemsKey);
    if (legacyLists != null) await prefs.remove(_listsKey);
  }

  @override
  Future<List<MediaItem>> loadItems() async {
    final rows = await (await _db).query('media_items', orderBy: 'rowid');
    return rows.map((row) => MediaItem.fromJson(jsonDecode(row['data'] as String) as Map<String, dynamic>)).toList();
  }

  @override
  Future<void> saveItems(List<MediaItem> items) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('media_items');
      final batch = txn.batch();
      for (final item in items) {
        batch.insert('media_items', {'id': item.id, 'data': jsonEncode(item.toJson())});
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<List<Map<String, dynamic>>> loadLists() async {
    final rows = await (await _db).query('user_lists', orderBy: 'rowid');
    return rows.map((row) => Map<String, dynamic>.from(jsonDecode(row['data'] as String) as Map)).toList();
  }

  @override
  Future<void> saveLists(List<Map<String, dynamic>> lists) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('user_lists');
      final batch = txn.batch();
      for (final list in lists) {
        final id = list['id'];
        if (id is String) batch.insert('user_lists', {'id': id, 'data': jsonEncode(list)});
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> close() async { await _database?.close(); _database = null; }
}
