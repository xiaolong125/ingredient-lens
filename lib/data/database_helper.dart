import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/chat_message.dart';
import '../models/compare_record.dart';
import '../models/scan_record.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'ingredient_lens.db');
    _db = await openDatabase(
      fullPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE scan_records (
            id TEXT PRIMARY KEY,
            product_name TEXT NOT NULL,
            score INTEGER NOT NULL,
            rating_level TEXT NOT NULL,
            one_line_summary TEXT NOT NULL,
            image_paths_json TEXT NOT NULL,
            analysis_json TEXT NOT NULL,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            user_note TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.execute('''
          CREATE TABLE chat_messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            record_id TEXT NOT NULL,
            role TEXT NOT NULL,
            content TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_chat_record_id ON chat_messages(record_id)',
        );
        await _createCompareTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createCompareTable(db);
        }
        if (oldVersion < 3) {
          try {
            await db.execute(
              "ALTER TABLE compare_records ADD COLUMN records_json TEXT NOT NULL DEFAULT ''",
            );
          } catch (_) {
            // Column already exists if created fresh on v3.
          }
        }
      },
    );
    return _db!;
  }

  Future<void> _createCompareTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS compare_records (
        id TEXT PRIMARY KEY,
        record_a_id TEXT NOT NULL,
        record_b_id TEXT NOT NULL,
        record_a_json TEXT NOT NULL,
        record_b_json TEXT NOT NULL,
        records_json TEXT NOT NULL DEFAULT '',
        ai_verdict TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  /// Copies picked temporary images into app-private storage so they survive OS cache cleanup.
  Future<List<String>> persistImages(String recordId, List<String> tempPaths) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(docsDir.path, 'scan_images'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    final savedPaths = <String>[];
    for (var i = 0; i < tempPaths.length; i++) {
      final src = File(tempPaths[i]);
      if (!await src.exists()) continue;
      final ext = p.extension(src.path).isNotEmpty ? p.extension(src.path) : '.jpg';
      final dstPath = p.join(imagesDir.path, '${recordId}_$i$ext');
      await src.copy(dstPath);
      savedPaths.add(dstPath);
    }
    return savedPaths;
  }

  Future<void> insertRecord(ScanRecord record) async {
    final db = await database;
    await db.insert(
      'scan_records',
      record.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateRecord(ScanRecord record) async {
    final db = await database;
    await db.update(
      'scan_records',
      record.toDbMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<List<ScanRecord>> getAllRecords() async {
    final db = await database;
    final rows = await db.query(
      'scan_records',
      orderBy: 'created_at DESC',
    );
    return rows.map(ScanRecord.fromDbMap).toList();
  }

  Future<ScanRecord?> getRecordById(String id) async {
    final db = await database;
    final rows = await db.query(
      'scan_records',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ScanRecord.fromDbMap(rows.first);
  }

  Future<void> setFavorite(String id, bool isFavorite) async {
    final db = await database;
    await db.update(
      'scan_records',
      {'is_favorite': isFavorite ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteRecord(ScanRecord record, {bool deleteFiles = false}) async {
    final db = await database;
    await db.delete('scan_records', where: 'id = ?', whereArgs: [record.id]);
    await db.delete('chat_messages', where: 'record_id = ?', whereArgs: [record.id]);
    if (deleteFiles) {
      for (final path in record.imagePaths) {
        try {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}
      }
    }
  }

  Future<List<ChatMessage>> getChatMessages(String recordId) async {
    final db = await database;
    final rows = await db.query(
      'chat_messages',
      where: 'record_id = ?',
      whereArgs: [recordId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(ChatMessage.fromDbMap).toList();
  }

  Future<int> insertChatMessage(ChatMessage message) async {
    final db = await database;
    return db.insert('chat_messages', message.toDbMap());
  }

  Future<void> clearChatMessages(String recordId) async {
    final db = await database;
    await db.delete(
      'chat_messages',
      where: 'record_id = ?',
      whereArgs: [recordId],
    );
  }

  Future<void> upsertCompareRecord(CompareRecord record) async {
    final db = await database;
    await db.insert(
      'compare_records',
      record.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<CompareRecord>> getAllCompareRecords() async {
    final db = await database;
    final rows = await db.query(
      'compare_records',
      orderBy: 'updated_at DESC',
    );
    return rows.map(CompareRecord.fromDbMap).toList();
  }

  Future<void> deleteCompareRecord(String id) async {
    final db = await database;
    await db.delete('compare_records', where: 'id = ?', whereArgs: [id]);
  }

  static List<IngredientStat> computeKeyIngredientStats(List<ScanRecord> records) {
    final counts = <String, int>{};
    final riskMap = <String, String>{};

    for (final record in records) {
      final seenInRecord = <String>{};
      for (final item in record.analysis.ingredients) {
        if (!item.isKeyFocus && item.riskLevel == 'safe') continue;
        final normalized = item.name.trim();
        if (normalized.isEmpty || seenInRecord.contains(normalized)) continue;
        seenInRecord.add(normalized);
        counts[normalized] = (counts[normalized] ?? 0) + 1;
        riskMap[normalized] = _higherRisk(riskMap[normalized], item.riskLevel);
      }
    }

    final stats = counts.entries
        .map(
          (e) => IngredientStat(
            name: e.key,
            count: e.value,
            riskLevel: riskMap[e.key] ?? 'medium',
          ),
        )
        .toList();

    stats.sort((a, b) {
      final countCmp = b.count.compareTo(a.count);
      if (countCmp != 0) return countCmp;
      return a.name.compareTo(b.name);
    });
    return stats;
  }

  static String _higherRisk(String? a, String b) {
    const order = {'high': 3, 'medium': 2, 'low': 1, 'safe': 0};
    if (a == null) return b;
    return (order[b] ?? 0) > (order[a] ?? 0) ? b : a;
  }
}
