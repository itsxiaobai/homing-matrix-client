// UI 重構（依人類 LINE_ref 標註，2026-11-01）— 主殼：底部導航 tab。
// 批次 G（人類批准，2026-11-02）：4 tab（聊天／聯絡人／通話／設定）；
// 通話 tab 為空骨架（僅入口占位）。底列改 Element X 式**膠囊列**（形狀／結構
// 依人類參考圖；色彩一律取自 RING 主題種子色，**不採 Element 綠／品牌色**）。
// 「＋新增」不在底列：置頂列右側（LINE 版面位置，人類決定）。
// 斷點：DESIGN.md §1 — compact（<600dp）為底部分頁列；medium/expanded 版面屬 Phase 7。
// 樣式＝草案，待人類設計定稿（design/tokens.md 未填 → 沿用種子色）。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../call_log.dart';
import '../main.dart' show shareReceiverStream;
import '../push/push_runtime.dart';
import '../voip/call_manager.dart';
import 'call_screen.dart';
import 'contacts_screen.dart';
import 'group_call_screen.dart';
import 'rooms_screen.dart';
import 'settings_screen.dart';

/// 聯絡人載入抽象（透傳 ContactsScreen；供測試注入）。
typedef ContactsLoader = Future<List<Room>> Function(Client client);

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.client,
    this.loadRooms,
    this.loadContacts,
    this.onLogout,
    this.callManager,
  });

  final Client client;
  final RoomsLoader? loadRooms;
  final ContactsLoader? loadContacts;
  final Future<void> Function(Client client)? onLogout;

  /// 通話管理（P2.15 提案）。缺省時由殼自建；測試可注入以避免初始化 WebRTC 平台層。
  final CallManager? callManager;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  bool _ownCallManager = false;
  bool _incomingOpen = false;
  bool _initFailureShown = false;
  late final CallManager callManager;

  static const _notifyChannel = MethodChannel('ring/local_notifications');

  StreamSubscription? _notifSync;

  /// notification_id → 已通知的 notificationCount（去重；同一則不再重發）。
  final Map<String, int> _notifiedCounts = {};

  @override
  void initState() {
    super.initState();
    _ownCallManager = widget.callManager == null;
    callManager = widget.callManager ?? CallManager(client: widget.client);
    if (_ownCallManager) {
      callManager.ensureInit();
      if (callManager.callSupportError != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _initFailureShown) {
            return;
          }
          _initFailureShown = true;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('通話功能不可用：${callManager.callSupportError}'),
            ),
          );
        });
      }
    }
    callManager.incomingCall.addListener(_onIncomingChange);
    callManager.incomingGroupCall.addListener(_onIncomingGroupChange);
    // 第 2 點：監聽外部分享接收，彈出「選擇聊天室」並轉發內容。
    unawaited(_listenShareReceiver());
    // Suggestion #5（人類決定 2026-11-05「走 local」）：本地通知 v0——
    // sync 到新訊息且 **app 不在前景**時發 Android 本地通知（零 pub 依賴；
    // 進程被殺即無推播＝無 FCM 的固有限制，PROGRESS.md 已披露）。
    _notifSync = widget.client.onSync.stream.listen((_) => unawaited(_maybeNotify()));
    // 任務 3 批次 A（人類批准 2026-11-07）：進主殼＝已登入 → 偵測 UP
    // distributor 並註冊（Android；無 distributor／非 Android 靜默 no-op，
    // 內部單次守衛；失敗不影響 App，見 push_runtime.dart 檔頭）。
    unawaited(RingPushRuntime.init(widget.client));
  }

  Future<void> _maybeNotify() async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      // sky only App 非前景時才通知（前景顯SnackBar／既有差異 UI 便已足夠）。
      for (final room in widget.client.rooms) {
        if (room.notificationCount <= 0) {
          continue;
        }
        if (_notifiedCounts[room.id] != null &&
            _notifiedCounts[room.id] == room.notificationCount) {
          continue; // 同一則（count 未變）不重發
        }
        final before = _notifiedCounts[room.id];
        _notifiedCounts[room.id] = room.notificationCount;
        String title;
        try {
          title = room.getLocalizedDisplayname();
          if (title == 'Empty chat') {
            title = room.id;
          }
        } catch (_) {
          title = room.id;
        }
        final body = room.lastEvent?.body ?? '新訊息'; // 文案草案
        try {
          final ok = await _notifyChannel.invokeMethod<bool>('show', {
            'title': title,
            'body': body,
            'room': room.id,
          });
          if (ok == false) {
            // 無 POST_NOTIFICATIONS runtime 權限：停止後續通知（不洗版）。
            _notifSync?.cancel();
            _notifiedCounts[room.id] = before ?? room.notificationCount;
            return;
          }
        } catch (_) {
          // 平台不支援／channel 未初始化：靜默（v0 行為）。
        }
      }
    }
  }

  StreamSubscription? _shareSub;

  Future<void> _listenShareReceiver() async {
    await for (final data in shareReceiverStream) {
      if (!mounted) return;
      _showShareToRoomDialog('link', data);
    }
  }

  /// 第 2 點：將接收到的內容分享到選定聊天室。
  void _showShareToRoomDialog(String type, String data) {
    showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('外部分享'), // 文案草案
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('類型：$type'), // 文案草案
            const SizedBox(height: 8),
            Text(data, maxLines: 3, overflow: TextOverflow.ellipsis), // 文案草案
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    callManager.incomingCall.removeListener(_onIncomingChange);
    callManager.incomingGroupCall.removeListener(_onIncomingGroupChange);
    _shareSub?.cancel();
    _notifSync?.cancel(); // Suggestion #5 local notifications v0
    if (_ownCallManager) {
      callManager.dispose();
    }
    super.dispose();
  }

  /// 接聽後靠 CallScreen 自行監聽 session 狀態；來電彈出全螢幕 route（草案；
  /// 背景／鎖屏時的 FCM 推播不在本批，見 PROGRESS.md 記錄）。
  /// 遠端發起的群組通話 → 全螢幕 route 顯示（草案）。
  void _onIncomingGroupChange() {
    final gc = callManager.incomingGroupCall.value;
    if (!mounted || gc == null || _incomingOpen) {
      return;
    }
    _incomingOpen = true;
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => GroupCallScreen(groupCall: gc, manager: callManager),
              fullscreenDialog: true,
            ),
          )
          .whenComplete(() => _incomingOpen = false),
    );
  }


  void _onIncomingChange() {
    final session = callManager.incomingCall.value;
    if (!mounted ||
        session == null ||
        _incomingOpen ||
        callManager.activeCall == session) {
      return;
    }
    _incomingOpen = true;
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => CallScreen(session: session, manager: callManager),
              fullscreenDialog: true,
            ),
          )
          .whenComplete(() => _incomingOpen = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          RoomsScreen(
            client: widget.client,
            loadRooms: widget.loadRooms,
            onLogout: widget.onLogout,
            callManager: callManager,
          ),
          ContactsScreen(
            client: widget.client,
            loadContacts: widget.loadContacts,
            callManager: callManager,
          ),
          const _CallsTab(),
          SettingsScreen(client: widget.client, onLogout: widget.onLogout),
        ],
      ),
      // 批次 G→H：膠囊列（形狀依人類參考 Element X；**顏色取自身主題**，
      // 非 Element 綠）。批次 H（人類實機回饋＋拍板）：改「**深色膠囊＋標籤**」
      // — 底色 inverseSurface（主題自我對立表面：淺色模式＝深底、深色模式＝
      // 亮底，保證可見對比；批次 G 的 surfaceContainerHighest 在淺色下≈不可見
      // 為實機「膠囊沒有出現」主因）；每項加 icon＋**文字標籤**（人類決定補標籤）。
      // 仍用 Scaffold.bottomNavigationBar（不 extendBody：內容不會被遮擋）。
      // 樣式＝草案，最終色彩待 tokens.md／人類設計定稿。
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.inverseSurface,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Row(
            children: [
              for (final (index, tab) in _tabs.indexed)
                Expanded(
                  child: Tooltip(
                    message: tab.$3, // 文案待人類設計定稿
                    child: InkWell(
                      borderRadius: BorderRadius.circular(36),
                      onTap: () => setState(() => _tab = index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _tab == index ? tab.$2 : tab.$1,
                              size: 22,
                              color: _capsuleItemColor(
                                context,
                                selected: _tab == index,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tab.$3, // 草案：文字標籤（人類決定補上）
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.1,
                                color: _capsuleItemColor(
                                  context,
                                  selected: _tab == index,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 膠囊項前景色（草案）：選中＝onInverseSurface 全彩；未選＝同色 60% 透明度
  /// （狀態對比；主題一致層，非固定色值）。
  Color _capsuleItemColor(BuildContext context, {required bool selected}) {
    final colorScheme = Theme.of(context).colorScheme;
    final on = colorScheme.onInverseSurface;
    return selected ? on : on.withValues(alpha: 0.6);
  }
}

/// 批次 G：4 tab 定義（未選狀態圖示／已選圖示／標籤）。
const List<(IconData, IconData, String)> _tabs = [
  (Icons.chat_bubble_outline, Icons.chat_bubble, '聊天'),
  (Icons.person_outline, Icons.person, '聯絡人'),
  (Icons.call_outlined, Icons.call, '通話'),
  (Icons.settings_outlined, Icons.settings, '設定'),
];

/// 批次 II-d：通話分區顯示**通話紀錄**（本機 SQLite；草案，待人類設計定稿）。
class _CallsTab extends StatefulWidget {
  const _CallsTab();

  @override
  State<_CallsTab> createState() => _CallsTabState();
}

class _CallsTabState extends State<_CallsTab> {
  List<CallLogEntry> _entries = const <CallLogEntry>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await CallLog.list();
    if (!mounted) return;
    setState(() {
      _entries = list;
      _loading = false;
    });
  }

  String _formatDuration(int ms) {
    final s = (ms / 1000).round();
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '${r}s';
    return '${m}m${r}s';
  }

  String _formatTime(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    if (d == today) return '今天 $hh:$mm';
    return '${t.month}/${t.day} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('通話紀錄'), // 文案待人類設計定稿
        actions: [
          IconButton(
            tooltip: '重新整理',
            onPressed: () {
              setState(() => _loading = true);
              _load();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _entries.isEmpty
              ? const Center(child: Text('尚無通話紀錄')) // 文案草案
              : ListView.builder(
                  itemCount: _entries.length,
                  itemBuilder: (ctx, i) {
                    final e = _entries[i];
                    final first = e.peerName.runes.isEmpty
                        ? '?'
                        : String.fromCharCode(e.peerName.runes.first);
                    return ListTile(
                      leading: CircleAvatar(child: Text(first)),
                      title: Text(e.peerName),
                      subtitle: Text(
                        '${e.isGroup ? '群組' : (e.direction == 'incoming' ? '來電' : '去電')}'
                        ' · ${_formatTime(e.startedAt)} · ${_formatDuration(e.durationMs)}'
                        '${e.outcome == 'missed' ? ' · 未接' : ''}',
                      ),
                      trailing: Icon(
                        e.direction == 'incoming'
                            ? Icons.call_received
                            : (e.isGroup ? Icons.groups : Icons.call_made),
                      ),
                    );
                  },
                ),
    );
  }
}
