// UI 重構（依人類 LINE_ref 標註，2026-11-01）— 主殼：底部導航 tab。
// 批次 G（人類批准，2026-11-02）：4 tab（聊天／聯絡人／通話／設定）；
// 通話 tab 為空骨架（僅入口占位）。底列改 Element X 式**膠囊列**（形狀／結構
// 依人類參考圖；色彩一律取自 RING 主題種子色，**不採 Element 綠／品牌色**）。
// 「＋新增」不在底列：置頂列右側（LINE 版面位置，人類決定）。
// 斷點：DESIGN.md §1 — compact（<600dp）為底部分頁列；medium/expanded 版面屬 Phase 7。
// 樣式＝草案，待人類設計定稿（design/tokens.md 未填 → 沿用種子色）。
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../call_log.dart';
import '../app_settings.dart';
import '../emergency_feed.dart'; // 批次十六：PWS RSS 緊急示警（官方 NCDR feed）
import '../main.dart' show shareReceiverStream;
import '../push/push_runtime.dart';
import '../voip/call_manager.dart';
import 'call_screen.dart';
import 'chat_screen.dart'; // 批次十四：點開通知進對應聊天室
import 'contacts_screen.dart';
import 'group_call_screen.dart';
import 'notification_settings_screen.dart'; // 批次十二②偏好執行緒
import 'rooms_screen.dart';
import 'settings_screen.dart';
import 'share_to_room_screen.dart'; // 批次十三：外部分享「Send to」picker/// 聯絡人載入抽象（透傳 ContactsScreen；供測試注入）。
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

  /// 批次十二②修：POST_NOTIFICATIONS 被拒旗標（授予後由權限執行緒解除，
  /// 不再永久 cancel 輪詢訂閱）。
  bool _notifyPermDenied = false;

  static const _notifyChannel = MethodChannel('ring/local_notifications');

  StreamSubscription? _notifSync;

  /// notification_id → 已通知的 notificationCount（去重；同一則不再重發）。
  final Map<String, int> _notifiedCounts = {};

  // 批次十六：PWS RSS 緊急示警（官方 NCDR 聚合 feed；僅首頁橫幅、不彈
  // 通知＝人類決定 2026-11-07）。Timer.periodic 老舊 API 於 widget 測試會
  // 掛「Timer 仍 pending」→ 測試環境（FLUTTER_TEST）不啟動輪詢。
  Timer? _emergencyTimer;
  List<EmergencyAlert> _emergencyAlerts = const [];
  String _lastEmergencyFp = '';

  /// 批次十二②修：權限授予 → 解除被拒旗標＋立即補一輪。_maybeNotify 自帶
  /// lifecycle／去重判斷；修復「事後去系統設定授權仍要重開 App」的舊行為。
  void _onNotificationPermissionChanged() {
    if (ringNotificationPermission.value == true && _notifyPermDenied) {
      _notifyPermDenied = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _ownCallManager = widget.callManager == null;
    // 批次十二②：啟動即還原通知偏好（總開關／訊息內容顯示／系統權限現狀）。
    unawaited(loadNotificationPrefs());
    ringNotificationPermission.addListener(_onNotificationPermissionChanged);
    // 批次十四：讀回持久化的「已通知 count」（per room），避免重開 App
    // 後把「靜音前已收、未彈過」的舊訊息重新彈出（main_shell L67）。
    unawaited(_restoreNotifiedCounts());
    // 批次十六：進殼即抓一次 PWS 示警，之後每 15 分鐘（僅前景，人類決定）。
    _startEmergencyPolling();
    // 批次十四：原生通知欄「已讀／回覆／開啟房間」動作由 MainActivity
    // 轉發至此（MethodChannel invokeMethod "notification_action"）。
    _notifyChannel.setMethodCallHandler((call) async {
      if (call.method == 'notification_action') {
        final args = call.arguments;
        if (args is Map) {
          await _onNotifAction(Map<String, dynamic>.from(args));
        }
      }
      return null;
    });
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
    // 批次十二②修：權限被拒旗標（不再永久 cancel；授予後解除）。
    if (_notifyPermDenied) {
      return;
    }
    // 批次十二②：通知設定總開關（通知設定頁；關＝完全不發本地通知）。
    if (!ringNotificationsEnabled.value) {
      return;
    }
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
        // 批次十四：寫入即持久化（per room），重開 App 不會重發舊 count。
        unawaited(
          AppSettings.set('notif_count_${room.id}', room.notificationCount.toString()),
        );
        String title;
        try {
          title = room.getLocalizedDisplayname();
          if (title == 'Empty chat') {
            title = room.id;
          }
        } catch (_) {
          title = room.id;
        }
        // 批次十二②：「顯示訊息內容」關＝通知正文隱藏（同 LINE Message previews）。
        final body = ringNotificationPreview.value
            ? (room.lastEvent?.body ?? '新訊息') // 文案草案
            : '新訊息'; // 文案草案
        try {
          final ok = await _notifyChannel.invokeMethod<bool>('show', {
            'title': title,
            'body': body,
            'room': room.id,
          });
          if (ok == false) {
            // 無 POST_NOTIFICATIONS runtime 權限：批次十二②修——舊版把
            // `_notifSync` 永久 cancel，即使事後去系統設定授權也要重開 App。
            // 改旗標＋權限執行緒（授予即解除＝重新武裝，人類實測路徑）。
            _notifyPermDenied = true;
            unawaited(checkNotificationPermission().then((g) {
              ringNotificationPermission.value = g;
            }));
            _notifiedCounts[room.id] = before ?? room.notificationCount;
            // 回滾 kv（權限未授權，不應標記為已通知）。
            if (before == null) {
              unawaited(AppSettings.remove('notif_count_${room.id}').catchError((_) {}));
            } else {
              unawaited(
                AppSettings.set('notif_count_${room.id}', before.toString())
                    .catchError((_) {}),
              );
            }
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
      // 批次十三（人類批准 2026-11-07；參考 EX 截圖 share_EX/_labeled.png）：
      // 舊 stub dialog（只顯示 type/data、無房間選擇無送出）改為 EX 式
      // 「Send to」房間選擇器（搜尋＋多選 checkbox＋右上送出），實際把內容
      // `Room.sendTextEvent` 到選中房間（官方 API）。
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ShareToRoomScreen(client: widget.client, content: data),
        ),
      );
    }
  }

  @override
  void dispose() {
    callManager.incomingCall.removeListener(_onIncomingChange);
    callManager.incomingGroupCall.removeListener(_onIncomingGroupChange);
    ringNotificationPermission.removeListener(_onNotificationPermissionChanged);
    _shareSub?.cancel();
    _notifSync?.cancel(); // Suggestion #5 local notifications v0
    _emergencyTimer?.cancel(); // 批次十六：PWS 示警輪詢
    if (_ownCallManager) {
      callManager.dispose();
    }
    super.dispose();
  }

  // 批次十六：PWS 示警輪詢（僅 App 前景；後台 Dart timer 會被系統凍結，
  // 不另做背景服務＝無 FCM 限制的既定披露延續）。進殼即抓一次＋每 15 分鐘。
  // widget 測試環境（FLUTTER_TEST）不啟動，避免 pending Timer 與網路。
  void _startEmergencyPolling() {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    unawaited(_pollEmergency());
    _emergencyTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => unawaited(_pollEmergency()),
    );
  }

  Future<void> _pollEmergency() async {
    try {
      final alerts = await fetchEmergencyAlerts();
      if (!mounted) {
        return;
      }
      // entry id 指紋：無變化不 setState（對齊 _loadEmergency 模式）。
      final fp = alerts.map((a) => a.id).join('|');
      if (fp == _lastEmergencyFp) {
        return;
      }
      _lastEmergencyFp = fp;
      setState(() => _emergencyAlerts = alerts);
    } on Object {
      // 靜默：失敗保原狀，下次輪詢重試（不重試轟炸）。
    }
  }

  // 批次十四：啟動時把「已通知的 count」從 app_settings.db kv 讀回（per room）。
  // 避免重開 App 後，_notifiedCounts 為空，把「靜音前已收但未彈過」的舊
  // 訊息重新彈出（即「軟體重開後一直跳出靜音前收到的通知」的根因）。
  Future<void> _restoreNotifiedCounts() async {
    try {
      // kv 只能讀單一 key；這裡以 notif_count_<roomId> 儲存。rooms 尚未載入時
      // 先不做（_rooms 由 RoomsScreen 獨立管理），改由 _maybeNotify 寫入時
      // 即時持久化；此處只做「一次性讀回」保護（下次重開才生效）。
      // 採「寫入即持久化，讀取由 _maybeNotify 的首次比對補齊」策略：
      // 若 kv 有值但記憶體為空，則以 kv 值為準（避免重發）。
      for (final room in widget.client.rooms) {
        final v = await AppSettings.get('notif_count_${room.id}');
        if (v != null) {
          final n = int.tryParse(v);
          if (n != null) {
            _notifiedCounts[room.id] = n;
          }
        }
      }
    } on Object {
      // 無 DB 環境（測試）或讀取失敗：記憶體為空，下次有新訊息才會彈。
    }
  }

  // 批次十四：原生通知欄點選「已讀／回覆／開啟房間」後由 MainActivity
  // 轉發至此（MethodChannel 'ring/local_notifications' method "notification_action"）。
  Future<void> _onNotifAction(Map<String, dynamic> args) async {
    final action = args['action'] as String?;
    final roomId = args['room_id'] as String?;
    final replyText = args['reply_text'] as String?;
    if (roomId == null || action == null) {
      return;
    }
    final room = widget.client.rooms.firstWhere(
      (r) => r.id == roomId,
      orElse: () => throw StateError('room not found: $roomId'),
    );
    switch (action) {
      case 'read':
        // 已讀：官方 setReadMarker（每 read 恆送 public+private receipt；
        // client.dart receiptsPublicByDefault=true），並取消該房間通知。
        try {
          final last = room.lastEvent;
          if (last != null) {
            await room.setReadMarker(last.eventId);
          }
        } on Object {
          // 失敗不洗版；靜默。
        }
        break;
      case 'reply':
        // 回覆：官方 Room.sendTextEvent（加密房 SDK 自動加密，App 端不介入）。
        if (replyText != null && replyText.isNotEmpty) {
          try {
            await room.sendTextEvent(replyText);
          } on Object {
            // 發送失敗不洗版。
          }
        }
        break;
      case 'open':
        // 開啟聊天室：直接 push 對應的 ChatScreen（不須先進軟體首頁）。
        if (mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChatScreen(
                room: room,
                callManager: callManager,
              ),
            ),
          );
        }
        break;
    }
    // 任何動作後都取消該房間通知＋清記憶體，避免重複彈。
    try {
      await _notifyChannel.invokeMethod<bool>('cancel', {'room': roomId});
    } catch (_) {}
    _notifiedCounts.remove(roomId);
    unawaited(AppSettings.remove('notif_count_$roomId').catchError((_) {}));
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
            emergencyAlerts: _emergencyAlerts, // 批次十六：PWS 示警橫幅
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
