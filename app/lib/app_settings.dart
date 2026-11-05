// 批次 C（人類指示 2026-11-01）— 自訂背景／主題／字型／貼圖 的本機設定儲存。
// 使用 sqflite（已依賴）；所有偏好本機儲存，不送伺服器。
// 草案，待人類設計定稿。
import 'package:sqflite/sqflite.dart';

class AppSettings {
  AppSettings._();
  static Database? _db;

  static Future<Database> _open() async {
    if (_db != null) return _db!;
    // v3：新增 `drafts`（Suggestion #7＋#12 訊息草稿；per-room 本機持久化）。
    // 草稿僅**本機**儲存，不送伺服器。
    _db = await openDatabase(
      '${await getDatabasesPath()}/app_settings.db',
      version: 3,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE room_bg (room_id TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE stickers (id INTEGER PRIMARY KEY AUTOINCREMENT, path TEXT NOT NULL, name TEXT)',
        );
        await db.execute(
          'CREATE TABLE hidden_rooms (room_id TEXT PRIMARY KEY, hidden_at INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE drafts (room_id TEXT PRIMARY KEY, body TEXT NOT NULL)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'CREATE TABLE IF NOT EXISTS hidden_rooms (room_id TEXT PRIMARY KEY, hidden_at INTEGER NOT NULL)',
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            'CREATE TABLE IF NOT EXISTS drafts (room_id TEXT PRIMARY KEY, body TEXT NOT NULL)',
          );
        }
      },
    );
    return _db!;
  }

  static Future<String?> get(String key) async {
    final db = await _open();
    final rows = await db.query('kv', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  static Future<void> set(String key, String value) async {
    final db = await _open();
    await db.insert('kv', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> remove(String key) async {
    final db = await _open();
    await db.delete('kv', where: 'key = ?', whereArgs: [key]);
  }

  // --- per-room background ---
  static Future<String?> getRoomBackground(String roomId) async {
    final db = await _open();
    final rows = await db.query('room_bg', where: 'room_id = ?', whereArgs: [roomId]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  static Future<void> setRoomBackground(String roomId, String value) async {
    final db = await _open();
    await db.insert('room_bg', {'room_id': roomId, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> clearRoomBackground(String roomId) async {
    final db = await _open();
    await db.delete('room_bg', where: 'room_id = ?', whereArgs: [roomId]);
  }

  // --- stickers ---
  static Future<List<({int id, String path, String? name})>> listStickers() async {
    final db = await _open();
    final rows = await db.query('stickers', orderBy: 'id ASC');
    return rows
        .map((r) => (id: r['id'] as int, path: r['path'] as String, name: r['name'] as String?))
        .toList();
  }

  static Future<int> addSticker(String path, {String? name}) async {
    final db = await _open();
    return db.insert('stickers', {'path': path, 'name': name});
  }

  static Future<void> removeSticker(int id) async {
    final db = await _open();
    await db.delete('stickers', where: 'id = ?', whereArgs: [id]);
  }

  // --- hidden rooms（Issues：增加隱藏／刪除對話；本機過濾） ---
  static Future<Set<String>> hiddenRooms() async {
    final db = await _open();
    final rows = await db.query('hidden_rooms');
    return rows.map((r) => r['room_id'] as String).toSet();
  }

  static Future<void> hideRoom(String roomId) async {
    final db = await _open();
    await db.insert('hidden_rooms', {
      'room_id': roomId,
      'hidden_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> unhideRoom(String roomId) async {
    final db = await _open();
    await db.delete('hidden_rooms', where: 'room_id = ?', whereArgs: [roomId]);
  }

  // --- per-room 訊息草稿（Suggestion #7＋#12；本機持久化） ---
  static Future<String?> getDraft(String roomId) async {
    final db = await _open();
    final rows =
        await db.query('drafts', where: 'room_id = ?', whereArgs: [roomId]);
    if (rows.isEmpty) return null;
    return rows.first['body'] as String;
  }

  /// body 空字串＝清除草稿（送出後呼叫；避免殘留空列）。
  static Future<void> setDraft(String roomId, String body) async {
    final db = await _open();
    if (body.isEmpty) {
      await db.delete('drafts', where: 'room_id = ?', whereArgs: [roomId]);
      return;
    }
    await db.insert('drafts', {'room_id': roomId, 'body': body},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
