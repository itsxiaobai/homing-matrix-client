// 批次 C（人類指示 2026-11-01）— 自訂背景／主題／字型／貼圖 的本機設定儲存。
// 使用 sqflite（已依賴）；所有偏好本機儲存，不送伺服器。
// 草案，待人類設計定稿。
import 'package:sqflite/sqflite.dart';

class AppSettings {
  AppSettings._();
  static Database? _db;

  static Future<Database> _open() async {
    if (_db != null) return _db!;
    _db = await openDatabase(
      '${await getDatabasesPath()}/app_settings.db',
      version: 1,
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

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
