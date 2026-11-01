// 2.4 skeleton — 離線訊息佇列（本地 SQLite，網路恢復後由 SDK sync 觸發送出）
//
// ⚠️ 骨架：僅提供 enqueue / pending / drain 的最小介面；重試策略、
//   併發控制、失敗上限等留待後續強化。所有送出仍呼叫 SDK 官方
//   `Room.sendTextEvent`，App 端不寫加密邏輯。
import 'package:sqflite/sqflite.dart';
import 'package:matrix/matrix.dart';

class OfflineQueue {
  static Database? _db;

  static Future<Database> _open() async {
    if (_db != null) return _db!;
    _db = await openDatabase(
      '${await getDatabasesPath()}/offline_queue.db',
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE queue ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'room_id TEXT NOT NULL, '
          'body TEXT NOT NULL, '
          'created_at INTEGER NOT NULL)',
        );
      },
    );
    return _db!;
  }

  /// 將一則訊息排入離線佇列。
  static Future<int> enqueue(String roomId, String body) async {
    final db = await _open();
    return db.insert('queue', {
      'room_id': roomId,
      'body': body,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 取得所有待送訊息（舊的在前）。
  static Future<List<Map<String, Object?>>> pending() async {
    final db = await _open();
    return db.query('queue', orderBy: 'id ASC');
  }

  /// 移除已成功送出的佇列項目。
  static Future<void> remove(int id) async {
    final db = await _open();
    await db.delete('queue', where: 'id = ?', whereArgs: [id]);
  }

  /// 嘗試送出所有待送訊息；成功者移除，失敗者保留供下次重試。
  /// 由 RoomsScreen 的 onSync 監聽觸發（sync 成功代表連線恢復）。
  static Future<void> drain(Client client) async {
    final rows = await pending();
    for (final row in rows) {
      final id = row['id'] as int;
      final roomId = row['room_id'] as String;
      final body = row['body'] as String;
      final room = client.getRoomById(roomId);
      if (room == null) continue;
      try {
        await room.sendTextEvent(body);
        await remove(id);
      } catch (_) {
        // 保留供下次 sync 重試。
      }
    }
  }

  /// 待送數量（供 UI 顯示 badge，skeleton）。
  static Future<int> count() async {
    final db = await _open();
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM queue');
    return (r.first['c'] as int?) ?? 0;
  }
}
