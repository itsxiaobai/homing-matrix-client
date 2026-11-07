// 批次十三（人類批准 2026-11-07）：外部分享「Send to」房間選擇器骨架。
// 參考（僅參考結構、不仿製品牌樣式）：EX 截圖
// LINE_ref/new_ref/share_EX/Screenshot_20261102-222200_labeled.png ——
// 搜尋列＋房間列表（avatar＋名稱＋alias）＋**多選 checkbox**＋右上 Send。
// 依 AGENTS.md UI 規則＝草案／最小樣式（主題色），待人類定稿。
// 資料：官方 `client.rooms`／`room.getLocalizedDisplayname`／
// `room.canonicalAlias`／`room.sendTextEvent`（v0 僅連結／文字；
// 檔案型分享需 native intent 整線＝後續，見 PROGRESS.md）。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

class ShareToRoomScreen extends StatefulWidget {
  const ShareToRoomScreen({
    required this.client,
    required this.content,
    super.key,
  });

  final Client client;

  /// 分享內容（v0：連結或文字字串；外部分享接收端 app_links 只帶 uri）。
  final String content;

  @override
  State<ShareToRoomScreen> createState() => _ShareToRoomScreenState();
}

class _ShareToRoomScreenState extends State<ShareToRoomScreen> {
  final Set<String> _selectedRoomIds = {};
  String _query = '';
  bool _sending = false;

  /// 顯示名稱（同 rooms_screen 模式：官方 getLocalizedDisplayname →
  /// name → id 逐級退路；物件拋錯照退）。
  String _roomTitle(Room room) {
    try {
      final display = room.getLocalizedDisplayname();
      if (display.isEmpty || display == 'Empty chat') {
        final name = room.name;
        return name.isNotEmpty ? name : room.id;
      }
      return display;
    } catch (_) {
      final name = room.name;
      return name.isNotEmpty ? name : room.id;
    }
  }

  /// alias 列（EX 欄位；無 alias → 顯示 room.id）。
  String _roomSubtitle(Room room) {
    try {
      // 官方 Room.canonicalAlias（room.dart L313）＝非空 String；無 alias 為 ''。
      final alias = room.canonicalAlias;
      if (alias.isNotEmpty) {
        return alias;
      }
    } catch (_) {}
    return room.id;
  }

  /// 頭像 URL（存取可能因 db 未初始化拋錯 → null 圓字 fallback）。
  Uri? _roomAvatar(Room room) {
    try {
      return room.avatar;
    } catch (_) {
      return null;
    }
  }

  /// 右上「送出」（EX 欄位）：對選中房間逐一官方 `Room.sendTextEvent`；
  /// 部分失敗不中斷其餘（回報失敗清單）。
  Future<void> _send() async {
    if (_sending || _selectedRoomIds.isEmpty) {
      return;
    }
    setState(() => _sending = true);
    final failed = <String>[];
    var sent = 0;
    try {
      for (final room in widget.client.rooms) {
        if (_selectedRoomIds.contains(room.id)) {
          try {
            await room.sendTextEvent(widget.content);
            sent++;
          } catch (_) {
            failed.add(_roomTitle(room));
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          // 文案草案
          failed.isEmpty
              ? '已分享到 $sent 間聊天室'
              : '已分享到 $sent 間；失敗：${failed.join('、')}',
        ),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // 房間清單：官方 client.rooms（含搜尋過濾；名稱／alias 都比對）。
    final rooms = widget.client.rooms.where((room) {
      if (_query.isEmpty) {
        return true;
      }
      final q = _query.toLowerCase();
      return _roomTitle(room).toLowerCase().contains(q) ||
          _roomSubtitle(room).toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        // 文案草案（EX 欄位名）
        title: const Text('分享到聊天室'),
        actions: [
          TextButton(
            // EX 欄位：右上 Send（骨架＝TextButton；樣式待人類定稿）。
            onPressed: (_sending || _selectedRoomIds.isEmpty) ? null : _send,
            child: Text(
              _selectedRoomIds.isEmpty
                  ? '送出' // 文案草案
                  : '送出（${_selectedRoomIds.length}）', // 文案草案
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                // EX 欄位：搜尋列。
                hintText: '搜尋', // 文案草案
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: rooms.isEmpty
                ? const Center(
                    child: Text('沒有可分享的聊天室'), // 文案草案
                  )
                : ListView.builder(
                    itemCount: rooms.length,
                    itemBuilder: (context, i) {
                      final room = rooms[i];
                      final selected = _selectedRoomIds.contains(room.id);
                      return ListTile(
                        leading: _ShareRoomAvatar(
                          title: _roomTitle(room),
                          avatar: _roomAvatar(room),
                          client: widget.client,
                        ),
                        // EX 欄位：名稱＋alias。
                        title: Text(_roomTitle(room), maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          _roomSubtitle(room),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Checkbox(
                          // EX 欄位：多選 checkbox。
                          value: selected,
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _selectedRoomIds.add(room.id);
                            } else {
                              _selectedRoomIds.remove(room.id);
                            }
                          }),
                        ),
                        // 整列可選（checkbox 同步，多選）。
                        onTap: () => setState(() {
                          if (selected) {
                            _selectedRoomIds.remove(room.id);
                          } else {
                            _selectedRoomIds.add(room.id);
                          }
                        }),
                      );
                    },
                  ),
          ),
          if (_sending)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('送出中…'), // 文案草案
            ),
        ],
      ),
    );
  }
}

/// 房間頭像圓（骨架；同 rooms_screen _RoomAvatar 模式：官方
/// `Uri.getThumbnailUri`＋authenticated media；失敗退首字）。
class _ShareRoomAvatar extends StatelessWidget {
  const _ShareRoomAvatar({
    required this.title,
    required this.avatar,
    required this.client,
  });

  final String title;
  final Uri? avatar;
  final Client client;

  @override
  Widget build(BuildContext context) {
    final first = title.runes.isEmpty ? null : String.fromCharCode(title.runes.first);
    final url = avatar;
    if (url == null) {
      return CircleAvatar(child: Text(first ?? '?'));
    }
    return FutureBuilder<(Uri, bool)>(
      future: () async {
        final uri = await url.getThumbnailUri(client, width: 96, height: 96);
        final auth = await client.authenticatedMediaSupported();
        return (uri, auth);
      }(),
      builder: (context, snap) {
        if (snap.hasData) {
          final (uri, auth) = snap.data!;
          return CircleAvatar(
            backgroundImage: NetworkImage(
              uri.toString(),
              headers: auth
                  ? <String, String>{'authorization': 'Bearer ${client.accessToken}'}
                  : null,
            ),
          );
        }
        return CircleAvatar(child: Text(first ?? '?'));
      },
    );
  }
}
