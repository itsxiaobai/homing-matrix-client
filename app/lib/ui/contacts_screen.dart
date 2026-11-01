// 任務 Phase 1 / 1.7 — 聯絡人列表（skeleton draft，草案待人類設計）。
// UI 重構（依人類 LINE_ref 標註，2026-11-01）：自身頭部（頭像圓＋帳號）、
// 「好友／群組」兩個小節；不實作 LINE_ref 中被叉掉的區域（服務專區／推薦／廣告）。
// 僅 UI skeleton；不涉及加密。聯絡人由 SDK 的 direct chats 提供。
// 本地 cache：Task 1.7 引用 client.rooms 的 direct chat 房間作為「聯絡人」展示；
// 實際 cache 由 SDK internal DB 維護（matrix-dart-sdk）。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import 'add_friend_screen.dart';
import 'chat_screen.dart';
import '../voip/call_manager.dart';
import 'settings_screen.dart';

typedef ContactsLoader = Future<List<Room>> Function(Client client);

typedef ContactOpener = void Function(BuildContext context, Room room);

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    required this.client,
    this.loadContacts,
    this.openContact,
    this.callManager,
  });

  final Client client;
  final ContactsLoader? loadContacts;
  final ContactOpener? openContact;

  /// 通話管理（P2.15 提案）：透傳至 ChatScreen（null 時聊天畫面不顯示通話鈕）。
  final CallManager? callManager;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  String? _message;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Room>> _defaultLoad(Client client) async {
    return client.rooms;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _message = null;
    });

    List<Room> items;
    try {
      items = await (widget.loadContacts ?? _defaultLoad)(widget.client);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = '無法載入聯絡人：請檢查網路';
      });
      return;
    }
    if (!mounted) return;
    final direct = items.where((r) => r.isDirectChat).toList()
      ..sort((a, b) => b.latestEventReceivedTime
          .compareTo(a.latestEventReceivedTime));
    final groups = items.where((r) => !r.isDirectChat).toList()
      ..sort((a, b) => b.latestEventReceivedTime
          .compareTo(a.latestEventReceivedTime));
    setState(() {
      _loading = false;
      _friends = direct;
      _groups = groups;
    });
  }

  List<Room> _friends = const [];
  List<Room> _groups = const [];

  void _openAddFriend() {
    // SDK `Client.homeserver` 為 Uri?（連線後必為值）；此處僅作顯示提示用。
    final homeserver = widget.client.homeserver ?? Uri();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddFriendScreen(homeserver: homeserver),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('聯絡人'), // 文案待人類設計
        actions: [
          IconButton(
            tooltip: '加入好友（Matrix ID／QR）',
            onPressed: _openAddFriend,
            icon: const Icon(Icons.person_add_alt),
          ),
          IconButton(
            tooltip: '設定',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(client: widget.client),
                ),
              );
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                // 自身頭部（草案）：頭像圓＋帳號 ID；頭像圖片連線載入待定稿。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      CircleAvatar(
                        child: Text(_initialChecked(widget.client.userID)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.client.userID ?? '',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _sectionHeader('好友（${_friends.length}）'),
                if (_friends.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('沒有好友'),
                  )
                else
                  for (final room in _friends) _buildContactTile(room),
                _sectionHeader('群組（${_groups.length}）'),
                if (_groups.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('沒有群組'),
                  )
                else
                  for (final room in _groups) _buildContactTile(room),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_message!),
                  ),
              ],
            ),
    );
  }

  Widget _sectionHeader(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }

  Widget _buildContactTile(Room room) {
    final title = room.name.isNotEmpty ? room.name : room.id;
    // avatar 存取：非 direct chat 可安全讀取 m.room.avatar（不觸碰 db）；
    // direct chat 的 avatar 需 db（測試環境未初始化），以首字 fallback。
    Widget leading = CircleAvatar(child: Text(_initialChecked(title)));
    Uri? a;
    if (!room.isDirectChat) {
      try {
        a = room.avatar;
      } on Object {
        a = null;
      }
    }
    if (a != null) {
        leading = FutureBuilder<Uri>(
          future: a.getDownloadUri(widget.client),
          builder: (context, snap) {
            if (snap.hasData) {
              return CircleAvatar(backgroundImage: NetworkImage(snap.data!.toString()));
            }
            return CircleAvatar(child: Text(_initialChecked(title)));
          },
        );
      }

    return ListTile(
      leading: leading,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () => (widget.openContact ?? _defaultOpen)(context, room),
    );
  }

  static String _initialChecked(String? raw) {
    if (raw == null || raw.isEmpty || raw.runes.isEmpty) {
      return '?';
    }
    return String.fromCharCode(raw.runes.first);
  }

  void _defaultOpen(BuildContext context, Room room) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(room: room, callManager: widget.callManager),
      ),
    );
  }
}
