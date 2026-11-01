// 批次 B（人類指示 2026-11-01）— 聊天室釘選置頂。
// 儲存：Matrix account data（跨裝置同步）＋ 本機 sqflite（離線快取）。
// 事件類型：com.ring.pinned_rooms，內容 {"rooms": [roomId, ...]}。
// 草案，待人類設計定稿。
import 'package:sqflite/sqflite.dart';
import 'package:matrix/matrix.dart';

class PinnedRoomsStore {
  PinnedRoomsStore(this.client);

  final Client client;
  static const String _eventType = 'com.ring.pinned_rooms';
  Database? _db;

  Future<Database> _openDb() async {
    if (_db != null) return _db!;
    _db = await openDatabase(
      '${await getDatabasesPath()}/pinned_rooms.db',
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE pinned (room_id TEXT PRIMARY KEY, pinned_at INTEGER NOT NULL)',
        );
      },
    );
    return _db!;
  }

  /// 從本機快取載入釘選清單。
  Future<Set<String>> loadLocal() async {
    final db = await _openDb();
    final rows = await db.query('pinned');
    return rows.map((r) => r['room_id'] as String).toSet();
  }

  /// 從 Matrix account data 載入釘選清單。
  Set<String> loadRemote() {
    final ev = client.accountData[_eventType];
    final rooms = ev?.content['rooms'];
    if (rooms is List) {
      return rooms.map((e) => e.toString()).toSet();
    }
    return <String>{};
  }

  /// 合併本機與遠端（聯集），並寫回兩者。
  Future<Set<String>> sync() async {
    final local = await loadLocal();
    final remote = loadRemote();
    final merged = <String>{...local, ...remote};
    await _writeLocal(merged);
    await _writeRemote(merged);
    return merged;
  }

  Future<void> _writeLocal(Set<String> ids) async {
    final db = await _openDb();
    await db.delete('pinned');
    for (final id in ids) {
      await db.insert('pinned', {
        'room_id': id,
        'pinned_at': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  Future<void> _writeRemote(Set<String> ids) async {
    final uid = client.userID;
    if (uid == null) return;
    try {
      await client.setAccountData(uid, _eventType, {'rooms': ids.toList()});
    } catch (_) {
      // homeserver 不支援 account data 時忽略；本機快取仍有效。
    }
  }

  Future<void> pin(String roomId) async {
    final local = await loadLocal();
    final remote = loadRemote();
    final merged = <String>{...local, ...remote, roomId};
    await _writeLocal(merged);
    await _writeRemote(merged);
  }

  Future<void> unpin(String roomId) async {
    final local = await loadLocal();
    final remote = loadRemote();
    final merged = <String>{...local, ...remote}..remove(roomId);
    await _writeLocal(merged);
    await _writeRemote(merged);
  }

  Future<bool> isPinned(String roomId) async {
    final ids = await loadLocal();
    if (ids.contains(roomId)) return true;
    return loadRemote().contains(roomId);
  }

  void dispose() {
    _db?.close();
    _db = null;
  }
}
