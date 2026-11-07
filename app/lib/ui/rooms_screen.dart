// 任務：Phase 1 / 1.4 — 對話列表骨架（草案，待人類設計）
// UI 重構（依人類 LINE_ref 標註，2026-11-01）：頂部搜尋列＋QR 加好友鈕；
// 列表列＝頭像／名稱／預覽／時間（SDK lastEvent／notificationCount）。
// 依 AGENTS.md UI 規則：不寫死寬度、文案與版面待人類定稿草案。
// 邊界：本檔不觸碰加密邏輯；房間資料一律由 SDK（Matrix 官方）提供。
// 注意：骨架僅實作「開啟一對一／群組對話」入口；未讀徽章顯示官方
// `notificationCount`（不製作紅點吸引機制，僅顯示既有資料）。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import 'add_friend_screen.dart';
import 'chat_screen.dart';
import '../app_settings.dart';
import '../emergency_feed.dart'; // 批次十六：PWS RSS 緊急示警
import '../offline_queue.dart';
import '../pinned_rooms.dart';
import '../poll_compat.dart';
import '../voip/call_manager.dart';
import 'device_verification_dialog.dart';
import 'time_format.dart';

/// 恢復加密身分的動作抽象（供測試注入；預設呼叫 SDK 官方
/// `Client.initCryptoIdentity(reuseExistingStorageRecoveryKeyOrPassphrase:)`）。
typedef EncryptionRecovery = Future<void> Function(String recoveryKey);

/// 載入對話列表的抽象（供 widget 測試注入；預設用 SDK 的 roomsLoader＋rooms）。
typedef RoomsLoader = Future<List<Room>> Function(Client client);

/// 開啟單一對話的抽象（供測試注入；預設導向 ChatScreen）。
typedef RoomOpener = void Function(BuildContext context, Room room);

/// 單一房間的「顯示狀態指紋」（純函式，測試可直接呼叫；2026-11-06 修復）。
/// 只列入 UI 實際渲染的欄位：排序鍵（lastEvent）、名稱、預覽 body、
/// 未讀、釘選、隱藏、頭像、邀請狀態。任何會讓畫面變化的輸入變動都應
/// 改變這個字串；反之不渲染的欄位不列入（避免無意義重畫）。
String roomDisplayFingerprint(
  Room room, {
  required bool pinned,
  required bool hidden,
}) {
  final ev = room.lastEvent;
  // getLocalizedDisplayname 在部分房間狀態（如測試／未登入情境）可能擲錯；
  // 指紋函式必須永不擲錯（失敗→退回 room.id 保底）。
  String displayName;
  try {
    displayName = room.getLocalizedDisplayname();
  } catch (_) {
    displayName = room.id;
  }
  return [
    room.id,
    room.membership.name,
    pinned ? 'pin' : '',
    hidden ? 'hide' : '',
    '${room.notificationCount}',
    room.isUnread || room.markedUnread ? 'u' : '',
    displayName,
    ev?.eventId ?? '',
    '${ev?.originServerTs ?? 0}',
    ev?.body ?? '',
    room.avatar?.toString() ?? '',
  ].join('|');
}

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, required this.client, this.loadRooms, this.openRoom, this.onLogout, this.recoverEncryption, this.callManager, this.emergencyAlerts = const []});

  final Client client;
  final RoomsLoader? loadRooms;
  final RoomOpener? openRoom;

  /// 批次十六：PWS RSS 緊急示警（官方 NCDR 聚合 feed；由 main_shell 前景
  /// 輪詢（15 分鐘、僅 Actual＋未過期＋高風險類別＝人類決定 2026-11-07）。
  /// 預設空清單（測試無網路；banner-only 不彈通知）。
  final List<EmergencyAlert> emergencyAlerts;

  /// 通話管理（P2.15 提案）：透傳至 ChatScreen（null 時聊天畫面不顯示通話鈕）。
  final CallManager? callManager;

  /// 登出出口（骨架：回呼後由上一層導航；未提供則呼叫 SDK logout 並顯示訊息）。
  final Future<void> Function(Client client)? onLogout;

  /// 恢復加密身分（人類批准 2026-10-31）：呼叫 SDK 官方
  /// `initCryptoIdentity`；未提供則走官方預設路徑。
  final EncryptionRecovery? recoverEncryption;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  List<Room> _rooms = const [];
  String? _message;
  bool _loading = true;
  bool _encryptionRecovered = false;

  /// 批次 I③：Spaces 列表預設**收合**（人類指示「Spaces 不應出現在聊天頁」，
  /// 但仍保留「知道有哪些房間」的可展開入口）。
  bool _spacesExpanded = false;
  bool _draining = false;
  StreamSubscription? _roomUpdateSub;
  StreamSubscription<KeyVerification>? _verificationSub;
  bool _verificationDialogShowing = false;
  final _searchController = TextEditingController();
  String _search = '';
  Timer? _reloadTimer;

  PinnedRoomsStore? _pinnedStore;
  Set<String> _pinned = const {};

  /// Issues「增加隱藏／刪除對話」：本機隱藏清單（AppSettings.hidden_rooms）。
  Set<String> _hidden = const {};

  /// 房間列表顯示指紋（上次值）：逐房組合 UI 渲染欄位，避免整頁大判斷
  /// 只比「數量／第一間 id」造成的精靈式不刷新。
  String _lastRoomListFingerprint = '';

  /// 已隱藏聊天區塊（列表底部收合，草案 UI）。
  bool _hiddenExpanded = false;

  /// 批次十二⑤（Phase 4.2 草案）：首頁緊急訊息橫幅＝「公告房間」（room_info
  /// 本機旗標）的最新**官方**釘選訊息。觸發條件為草案，待人類定稿（可否決）。
  List<({String roomId, String title, String text})> _emergency = const [];
  String _lastEmergencyFingerprint = '';

  @override
  void initState() {
    super.initState();
    _pinnedStore = PinnedRoomsStore(widget.client);
    _pinnedStore!.sync().then((ids) {
      if (mounted) setState(() => _pinned = ids);
    }).catchError((_) {});
    _roomUpdateSub = widget.client.onSync.stream.listen((_) {
      _reloadTimer?.cancel();
      _reloadTimer = Timer(const Duration(milliseconds: 1000), () {
        if (mounted) {
          _load();
          _drainOfflineQueue();
        }
      });
    });
    _verificationSub = widget.client.onKeyVerificationRequest.stream.listen((request) {
      if (!mounted || _verificationDialogShowing) return;
      _verificationDialogShowing = true;
      showDeviceVerificationDialog(context, request).whenComplete(() {
        _verificationDialogShowing = false;
      });
    });
    _encryptionRecovered =
        widget.client.encryption?.crossSigning.isSelfSigned == true;
    _load();
  }

  @override
  void dispose() {
    _roomUpdateSub?.cancel();
    _verificationSub?.cancel();
    _searchController.dispose();
    _reloadTimer?.cancel();
    _pinnedStore?.dispose();
    super.dispose();
  }

  Future<List<Room>> _defaultLoad(Client client) async {
    // 首次同步前 rooms 為空；等待第一次 onSync 更新（骨架：不做精細等待，
    // 空房間也可能由「沒有對話」處理）。
    if (client.rooms.isEmpty) {
      try {
        await client.onSync.stream.first.timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    return client.rooms;
  }

  /// 釘選置頂（「聊天頁釘選聊天室應出現在最上方」）：統一排序入口。
  void _sortRooms() {
    final rooms = [..._rooms];
    final pinned = _pinned;
    rooms.sort((a, b) {
      final ap = pinned.contains(a.id);
      final bp = pinned.contains(b.id);
      if (ap != bp) return ap ? -1 : 1;
      return b.latestEventReceivedTime.compareTo(a.latestEventReceivedTime);
    });
    _rooms = rooms;
  }

  Future<void> _load() async {
    if (!mounted) {
      return;
    }
    final hadRooms = _rooms.isNotEmpty;
    if (!hadRooms) {
      setState(() {
        _loading = true;
        _message = null;
      });
    }

    List<Room> rooms;
    try {
      rooms = await (widget.loadRooms ?? _defaultLoad)(widget.client);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _message = '無法載入對話列表：請檢查網路';
      });
      return;
    }
    if (!mounted) {
      return;
    }
    try {
      _pinned = await _pinnedStore?.sync() ?? _pinned;
    } catch (_) {}
    try {
      _hidden = await AppSettings.hiddenRooms();
    } catch (_) {}
    // 僅在房間列表實際變更時更新，避免 sync 觸發的重複 rebuild。
    // 
    // 舊判斷＝「房間數變 || 第一間 id 變」：凡影響顯示但不動這兩項的更新
    // （未讀數、預覽文字、頭像、名稱、pin 同步、隱藏、邀請狀態）整列表
    // 不重畫 → 「頭像無法即時更新」「釘選殘留」等回報的共同根因。
    // 改為逐房「顯示狀態指紋」比對（只含 UI 實際渲染的欄位；成本遠低於
    // 每次 sync 的整頁 setState），有變才 setState＋重排序。
    final fingerprint = [
      for (final room in rooms)
        roomDisplayFingerprint(
          room,
          pinned: _pinned.contains(room.id),
          hidden: _hidden.contains(room.id),
        ),
    ].join('\n');
    final changed = fingerprint != _lastRoomListFingerprint;
    _lastRoomListFingerprint = fingerprint;
    if (changed) {
      try {
        _pinned = await _pinnedStore?.sync() ?? _pinned;
      } catch (_) {}
      if (mounted) {
        // 一律重排序（釘選＋時間）；舊實作把 sort 包在 changed 分支，
        // 且釘選變更後從不重排序 → 釘選房間留在原地。
        setState(() {
          _loading = false;
          _rooms = rooms;
          _sortRooms();
        });
      }
    } else {
      if (mounted && _loading) setState(() => _loading = false);
    }
    // 批次十二⑤：首頁緊急橫幅刷新（公告房間 ∩ 官方釘選；有變才 setState）。
    unawaited(_loadEmergency());
  }

  /// 批次十二⑤（Phase 4.2 草案）：橫幅資料＝AppSettings 公告房間旗標（純本機）
  /// ∩ `Room.pinnedEventIds`（官方 room.dart L185）最新一筆，內容查
  /// `Room.getEventById`（官方 room.dart L2225）。指紋比對避免每次 sync setState。
  Future<void> _loadEmergency() async {
    if (!mounted) {
      return;
    }
    Set<String> announce;
    try {
      announce = await AppSettings.announcementRooms();
    } catch (_) {
      return;
    }
    if (announce.isEmpty) {
      if (_lastEmergencyFingerprint.isNotEmpty) {
        _lastEmergencyFingerprint = '';
        if (mounted) {
          setState(() => _emergency = const []);
        }
      }
      return;
    }
    final roomList = [
      for (final room in widget.client.rooms)
        if (announce.contains(room.id)) room,
    ];
    final lines = <String>[];
    final banners = <({String roomId, String title, String text})>[];
    for (final room in roomList) {
      List<String> ids;
      try {
        ids = room.pinnedEventIds;
      } catch (_) {
        continue;
      }
      if (ids.isEmpty) {
        continue;
      }
      final id = ids.last;
      lines.add('${room.id}:$id');
      Event? ev;
      try {
        ev = await room.getEventById(id); // 官方（room.dart L2225）
      } catch (_) {}
      final body =
          (ev == null || ev.redacted) ? '' : (ev.body.isNotEmpty ? ev.body : '');
      if (body.isEmpty) {
        continue;
      }
      String name = room.id;
      try {
        final n = room.getLocalizedDisplayname(); // 官方（room.dart L228）
        if (n.isNotEmpty && n != 'Empty chat') {
          name = n;
        }
      } catch (_) {}
      banners.add((roomId: room.id, title: name, text: body));
    }
    final fp = lines.join('|');
    if (fp == _lastEmergencyFingerprint) {
      return;
    }
    _lastEmergencyFingerprint = fp;
    if (mounted) {
      setState(() => _emergency = banners);
    }
  }

  /// 批次十六：PWS 橫幅時間顯示（M/d HH:mm，本地時區；無 sent 回空）。
  String _alertTime(EmergencyAlert a) {
    final t = a.sent;
    if (t == null) {
      return '';
    }
    final l = t.toLocal();
    final mm = l.minute.toString().padLeft(2, '0');
    return '${l.month}/${l.day} ${l.hour.toString().padLeft(2, '0')}:$mm';
  }

  /// 點擊橫幅 → 開啟公告聊天室（骨架行為草案）。
  void _openEmergencyRoom(String roomId) {
    for (final room in widget.client.rooms) {
      if (room.id == roomId) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatScreen(room: room, callManager: widget.callManager),
          ),
        );
        return;
      }
    }
  }

  Future<void> _drainOfflineQueue() async {
    if (_draining) return;
    _draining = true;
    try {
      await OfflineQueue.drain(widget.client);
    } catch (_) {}
    _draining = false;
  }

  Future<void> _recoverEncryption() async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢復加密身分'), // 文案待 UI 定稿
        content: TextField(
          controller: controller,
          obscureText: true,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: 'Recovery key',
            hintText: '貼上 Element / matrix.org 產生的 recovery key',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('恢復'),
          ),
        ],
      ),
    );
    if (raw == null || raw.isEmpty || !mounted) {
      controller.dispose();
      return;
    }
    final key = raw.replaceAll(RegExp(r'\s+'), '');
    try {
      await (widget.recoverEncryption ?? _defaultRecoverEncryption)(key);
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _encryptionRecovered = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('加密身分已恢復；請在 Element 重新整理頁面以同步驗證狀態'),
        ),
      );
      try {
        await widget.client.sync();
      } catch (_) {}
      await _load();
    } catch (e) {
      if (!mounted) {
        controller.dispose();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('恢復失敗：$e')),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _defaultRecoverEncryption(String recoveryKey) async {
    if (widget.client.encryption == null) {
      throw StateError('加密引擎未啟用（vodozemac 未載入）');
    }
    // 確保 cross-signing 裝置金鑰已載入，否則 self-sign 不會執行、裝置維持未驗證。
    if (widget.client.userDeviceKeysLoading != null) {
      await widget.client.userDeviceKeysLoading!
          .timeout(const Duration(seconds: 8))
          .catchError((_) {});
    }
    // 官方 SDK API：reuse 既有 SSSS key，不 wipe 既有 cross-signing。
    if (widget.client.accountDataLoading != null) {
      await widget.client.accountDataLoading!
          .timeout(const Duration(seconds: 8))
          .catchError((_) {});
    }
    await widget.client.initCryptoIdentity(
      reuseExistingStorageRecoveryKeyOrPassphrase: recoveryKey,
    );
  }

  Future<void> _startDeviceVerification() async {
    if (widget.client.encryption == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加密引擎未啟用（vodozemac 未載入）')),
        );
      }
      return;
    }
    if (widget.client.userDeviceKeysLoading != null) {
      await widget.client.userDeviceKeysLoading!
          .timeout(const Duration(seconds: 8))
          .catchError((_) {});
    }
    if (widget.client.accountDataLoading != null) {
      await widget.client.accountDataLoading!
          .timeout(const Duration(seconds: 8))
          .catchError((_) {});
    }

    final self = widget.client.userDeviceKeys[widget.client.userID];
    final candidates = (self?.deviceKeys ?? <String, DeviceKeys>{})
        .entries
        .where((e) => e.key != widget.client.deviceID)
        .toList();

    if (candidates.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('找不到其他裝置；請確認 Element 已登入同一帳號並完成同步'),
          ),
        );
      }
      return;
    }

    if (!mounted) return;

    final chosen = await showDialog<DeviceKeys>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('選擇要驗證的裝置'),
        children: [
          for (final e in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(e.value),
              child: Text(
                '${e.value.deviceDisplayName ?? e.key} (${e.key})',
              ),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;

    KeyVerification request;
    try {
      request = await chosen.startVerification();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('啟動驗證失敗：$e')),
        );
      }
      return;
    }
    if (!mounted) return;
    _verificationDialogShowing = true;
    await showDeviceVerificationDialog(context, request);
    _verificationDialogShowing = false;
  }

  Future<void> _showDiagnostics() async {
    if (widget.client.userDeviceKeysLoading != null) {
      await widget.client.userDeviceKeysLoading!
          .timeout(const Duration(seconds: 5))
          .catchError((_) {});
    }
    if (widget.client.accountDataLoading != null) {
      await widget.client.accountDataLoading!
          .timeout(const Duration(seconds: 5))
          .catchError((_) {});
    }
    final enc = widget.client.encryption;
    final cs = enc?.crossSigning;
    final selfDevice = widget.client.userDeviceKeys[widget.client.userID]
        ?.deviceKeys[widget.client.deviceID];
    final status = 'encryption: ${enc != null}\n'
        'crossSigning.enabled: ${cs?.enabled}\n'
        'isSelfSigned: ${cs?.isSelfSigned}\n'
        'userDeviceKeys 載入: ${widget.client.userDeviceKeys.isNotEmpty}\n'
        'self device 在快取: ${selfDevice != null}\n'
        'self device 已簽章鏈: ${selfDevice?.hasValidSignatureChain(verifiedByTheirMasterKey: true)}\n'
        'accountData master secret: ${widget.client.accountData[EventTypes.CrossSigningMasterKey]?.content['encrypted'] is Map}\n'
        'accountData self_signing secret: ${widget.client.accountData[EventTypes.CrossSigningSelfSigning]?.content['encrypted'] is Map}\n'
        'vodozemac: ${enc != null} (engine present)';

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('驗證診斷'),
        content: SingleChildScrollView(child: Text(status)),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                final ok = await enc?.olmManager.uploadKeys(
                  uploadDeviceKeys: true,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('上傳裝置金鑰：${ok == true ? "完成" : "失敗/進行中"}')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('上傳失敗：$e')),
                  );
                }
              }
            },
            child: const Text('上傳裝置金鑰'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _selfSignWithRecoveryKey();
            },
            child: const Text('自我簽章（recovery key）'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('關閉'),
          ),
        ],
      ),
    );
  }

  /// 以 recovery key（或密碼）做自我簽章。人類批准 2026-11-06（任務 5）：
  /// 對應「上傳後已簽章鏈仍 false」的狀態——缺的是 selfSign 這步。
  /// 全程呼叫 SDK 官方 `CrossSigning.selfSign(keyOrPassphrase:)`
  /// （自動先按 recovery key 解；失敗再按密碼解），本檔不寫任何演算雅。
  /// 前提：本使用者的裝置金鑰快取已回填（空快取時 SDK `sign()` 會找到
  /// 無 keys 可簽而擲錯）——db_repair 修復後此路徑已通。
  Future<void> _selfSignWithRecoveryKey() async {
    final cs = widget.client.encryption?.crossSigning;
    final keyCache = widget.client.userDeviceKeys[widget.client.userID];
    if (cs == null || keyCache == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('加密引擎或金鑰快取未就緒；請先讓 sync 跑完再試')),
        );
      }
      return;
    }
    if (!mounted) return;
    final input = await showDialog<String>(
      context: context,
      builder: (c) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('以 recovery key 自我簽章'), // 文案草案
          content: TextField(
            controller: controller,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'recovery key 或密碼'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(null),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(c).pop(controller.text),
              child: const Text('簽章'),
            ),
          ],
        );
      },
    );
    if (input == null || !mounted) return;
    try {
      await cs.selfSign(keyOrPassphrase: input);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('自我簽章完成；重開驗證診斷確認「已簽章鏈」為 true')), // 文案草案
        );
      }
    } catch (e) {
      // 失敗原因透明顯示（Secrets not cached / Master pubkey 不符等）。
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('自我簽章失敗：$e')), // 文案草案
        );
      }
    }
  }

  Future<void> _onLogout() async {
    try {
      if (widget.onLogout != null) {
        await widget.onLogout!(widget.client);
      } else {
        await widget.client.logout();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = '登出失敗：請檢查網路');
      }
      return;
    }
    if (mounted) {
      setState(() => _message = '已登出');
      try {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _rooms
        .where((r) =>
            !_hidden.contains(r.id) &&
            (_search.isEmpty ||
                _roomTitle(r).toLowerCase().contains(_search.toLowerCase()) ||
                r.id.toLowerCase().contains(_search.toLowerCase())))
        .toList();
    // 已隱藏區塊同樣不參與主列表（取消隱藏在此區塊，草案 UI）。
    final hiddenRooms = _rooms.where((r) => _hidden.contains(r.id)).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('聊天'), // 文案待 UI 定稿；草案，非最終視覺
        actions: [
          // 恢復加密（異常時才出現；藍圖 1.5 保持原樣）。
          if (!_encryptionRecovered)
            TextButton(
              onPressed: _recoverEncryption,
              child: const Text('恢復加密'),
            ),
          // 批次 G（人類批准）：頂列固定「新增」鈕（＋改置頂右，
          // LINE 版面位置）→ 三項合一 sheet：建立聊天室／加入公開聊天室／加入好友。
          IconButton(
            tooltip: '新增', // 文案草案，待人類設計定稿
            onPressed: _showAddSheet,
            icon: const Icon(Icons.add),
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (value) {
              switch (value) {
                case 'verify':
                  _startDeviceVerification();
                case 'diag':
                  _showDiagnostics();
                case 'logout':
                  _onLogout();
              }
            },
            // 批次 G：建立／加入入口移至頂列「＋」（三項合一），本選單僅留低頻項。
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'verify', child: Text('驗證裝置')),
              PopupMenuItem(value: 'diag', child: Text('診斷')),
              PopupMenuItem(value: 'logout', child: Text('登出')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // 頂部搜尋列（草案，待人類設計定稿）；QR 鈕開啟既有 1.8 加好友畫面。
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _search = v.trim()),
                    decoration: const InputDecoration(
                      // 批次 III-a（人類指示）：「搜尋對話」→「搜尋聊天室」。
                      hintText: '搜尋聊天室',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(24)),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '加入好友（Matrix ID／QR）',
                  onPressed: _openAddFriend,
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ],
            ),
          ),
          // 批次十二⑤（Phase 4.2 草案）：緊急訊息橫幅座（new_ref/home 頂部職
          // 位）——公告房間的最新官方釘選訊息；點擊開啟聊天室。紅色系（配色
          // 與樣式待人類設計定稿）。
          for (final b in _emergency)
            Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.campaign_outlined),
                title: Text(
                  '緊急：${b.text}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ), // 文案草案
                subtitle: Text(b.title), // 來源聊天室名稱（文案草案）
                onTap: () => _openEmergencyRoom(b.roomId),
              ),
            ),
          // 批次十六：PWS RSS 緊急示警（官方 NCDR 聚合 feed；僅 Actual＋未
          // 過期＋高風險類別）。與「公告房間」橫幅並列同座（v0 無詳情頁；
          // onTap=null 不導航）。
          for (final e in widget.emergencyAlerts) ...[
            Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.warning_amber_outlined),
                title: Text(
                  '緊急：${e.category}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ), // 文案草案
                subtitle: Text(
                  '${e.sender}・${_alertTime(e)}\n${e.summary}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: null, // v0：無詳情頁（骨架；接力人類設計定稿）
              ),
            ),
          ],
          if (widget.emergencyAlerts.isNotEmpty)
            // 批次十六：顯名＋免責（政府資料開放授權條款第 3 條(二)顯名義務；
            // 資料機關可隨時停止提供／不負賠償 → 小字敘述）。文案草案。
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                '$kEmergencyFeedAttribution\n'
                '示警可能延遲或不完整；緊急時請以中央氣象署及地方政府原發布管道為準。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Text(
                          _message ??
                              (_rooms.isEmpty ? '沒有對話' : '沒有符合的對話'),
                        ),
                      )
                    : ListView(
                        children: [
                          if (filtered.any((r) => r.isSpace)) ...[
                            // 批次 I③：Spaces 預設收合；點標題展開（草案 UI）。
                            InkWell(
                              onTap: () => setState(() => _spacesExpanded = !_spacesExpanded),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      _spacesExpanded ? Icons.expand_more : Icons.chevron_right,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Spaces（${filtered.where((r) => r.isSpace).length}）',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_spacesExpanded)
                              for (final room in filtered.where((r) => r.isSpace))
                                // 批次 III-a（人類指示「Spaces 仍被視為聊天室，
                                // 應顯示所有可用 rooms」）：Space 不再像聊天室
                                // tile，點擊 → 列出該 Space 的所有可用聊天室。
                                _buildSpaceTile(room),
                            const Divider(),
                          ],
                          if (filtered.any((r) => !r.isSpace)) ...[
                            if (filtered.any((r) => r.isSpace))
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                                child: Text('對話', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            for (final room in filtered.where((r) => !r.isSpace)) _buildRoomTile(room),
                          ],
                          // 已隱藏對話（本機過濾，不刪伺服器資料）；收合展開。
                          if (hiddenRooms.isNotEmpty && _search.isEmpty) ...[
                            InkWell(
                              onTap: () => setState(() => _hiddenExpanded = !_hiddenExpanded),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      _hiddenExpanded ? Icons.expand_more : Icons.expand_less,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '已隱藏對話（${hiddenRooms.length}）', // 文案草案
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_hiddenExpanded)
                              for (final room in hiddenRooms)
                                ListTile(
                                  leading: const Icon(Icons.visibility_off_outlined),
                                  title: Text(_roomTitle(room)),
                                  trailing: TextButton(
                                    child: const Text('取消隱藏'), // 文案草案
                                    onPressed: () => _unhideRoom(room),
                                  ),
                                ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  /// 批次 III-a：Space tile（草案 UI；非聊天室 tile）。點擊列出所有可用聊天室。
  Widget _buildSpaceTile(Room space) {
    return ListTile(
      leading: const Icon(Icons.grid_view_outlined),
      title: Text(_roomTitle(space)),
      onTap: () => unawaited(_showSpaceRooms(space)),
    );
  }

  /// 批次 III-a（人類指示）：點 Space → 顯示該 Space 的所有可用聊天室。
  /// 資料來源：SDK 官方 hierarchy API（`Client.getSpaceHierarchy`，v1 端點），
  /// 含「尚未加入但可加入」的聊天室；點未加入者 → 直接加入再開啟（草案流程）。
  Future<void> _showSpaceRooms(Room space) async {
    final result = await showModalBottomSheet<Object?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  'Space 底下的聊天室（${_roomTitle(space)}）', // 文案草案
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
            ),
            Flexible(
              child: FutureBuilder<GetSpaceHierarchyResponse>(
                future: widget.client
                    .getSpaceHierarchy(space.id, maxDepth: 1, limit: 100)
                    .catchError((Object _) => GetSpaceHierarchyResponse(rooms: [])),
                builder: (ctx, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    );
                  }
                  final rooms = snap.data?.rooms ?? const <SpaceRoomsChunk$2>[];
                  if (rooms.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('此 Space 沒有可顯示的聊天室'),
                    );
                  }
                  return ListView(
                    children: [
                      for (final r in rooms.where((r) => r.roomType != 'm.space'))
                        ListTile(
                          leading: const Icon(Icons.chat_bubble_outline),
                          title: Text(r.name ?? r.canonicalAlias ?? r.roomId),
                          subtitle: Text(
                            '${r.numJoinedMembers} 人'
                            '${r.topic != null && r.topic!.isNotEmpty ? '・${r.topic}' : ''}', // 文案草案
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.pop(ctx, r.roomId),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    // 批次 III-a：sheet 回傳所選聊天室（pop(ctx, roomId)）。未加入者 →
    // 官方 `Client.joinRoom` 加入後開啟（草案流程；失敗以 SnackBar 告知）。
    final selected = result is String ? result : null;
    if (selected == null || !mounted) {
      return;
    }
    try {
      final joinedId = await widget.client.joinRoom(selected);
      await _load();
      if (!mounted) return;
      final room = widget.client.getRoomById(joinedId);
      if (room != null && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatScreen(room: room, callManager: widget.callManager),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加入失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 批次 G（人類批准）：頂列「＋」→ 三項合一 sheet
  /// （建立聊天室／加入公開聊天室／加入好友 QR）；選後 pop 回調交由既有方法接手。 
  Future<void> _showAddSheet() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('建立聊天室'), // 文案草案，待人類設計定稿
              onTap: () => Navigator.of(ctx).pop('create'),
            ),
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('加入公開聊天室'), // 文案草案
              onTap: () => Navigator.of(ctx).pop('join'),
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: const Text('加入好友（Matrix ID／QR）'), // 文案草案
              onTap: () => Navigator.of(ctx).pop('friend'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) {
      return;
    }
    switch (action) {
      case 'create':
        await _createRoom();
      case 'join':
        await _joinPublicRoom();
      case 'friend':
        _openAddFriend();
    }
  }

  Future<void> _createRoom() async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('建立聊天室'), // 草案文案
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: '名稱'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('建立')),
        ],
      ),
    );
    if (ok != true) {
      nameCtrl.dispose();
      return;
    }
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (name.isEmpty) return;
    try {
      final roomId = await widget.client.createRoom(name: name);
      final room = widget.client.getRoomById(roomId);
      if (room != null && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ChatScreen(room: room, callManager: widget.callManager)),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('建立失敗：$e')));
      }
    }
  }

  Future<void> _joinPublicRoom() async {
    try {
      var resp = await widget.client.queryPublicRooms();
      if (!mounted) return;
      // 批次 III-a（人類指示「公開聊天室提供搜尋功能」）：搜尋欄在頂部；
      // 送出 → 以官方 generic_search_term 重新查詢；輸入中 → 伺服器端即時過濾。
      String query = '';
      final selectedRaw = await showDialog<Object?>(
        context: context,
        builder: (ctx) {
          var list = resp.chunk;
          return StatefulBuilder(
            builder: (ctx, setLocal) {
              void searchLocal(String v) {
                query = v.trim();
                setLocal(() {
                  final rooms = resp.chunk;
                  list = query.isEmpty
                      ? rooms
                      : rooms.where((r) {
                          final name = r.name ?? '';
                          final alias = r.canonicalAlias ?? '';
                          final topic = r.topic ?? '';
                          return name.toLowerCase().contains(query.toLowerCase()) ||
                              alias.toLowerCase().contains(query.toLowerCase()) ||
                              topic.toLowerCase().contains(query.toLowerCase());
                        }).toList();
                });
              }

              return SimpleDialog(
                title: const Text('選擇公開聊天室'), // 草案文案
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: '搜尋聊天室', // 文案草案
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                      ),
                      onChanged: searchLocal,
                      onSubmitted: (v) async {
                        // 官方伺服器端搜尋（generic_search_term；草案流程）。
                        setLocal(() => list = const []);
                        try {
                          final r = await widget.client.queryPublicRooms(
                            filter: PublicRoomQueryFilter(
                              genericSearchTerm: v.trim(),
                            ),
                          );
                          resp = r;
                        } finally {
                          searchLocal(v);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('沒有符合的聊天室'), // 文案草案
                    ),
                  for (final r in list)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, r.roomId),
                      child: Text(r.name ?? r.roomId),
                    ),
                ],
              );
            },
          );
        },
      );
      if (selectedRaw is! String || !mounted) return;
      final selected = selectedRaw;
      final joinedId = await widget.client.joinRoom(selected);
      final room = widget.client.getRoomById(joinedId);
      if (room != null && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ChatScreen(room: room, callManager: widget.callManager)),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('加入失敗：$e')));
      }
    }
  }

  void _openAddFriend() {
    // SDK `Client.homeserver` 為 Uri?（連線後必為值）；此處僅作顯示提示用。
    final homeserver = widget.client.homeserver ?? Uri();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        // 批次 III-c：傳入 client → _defaultInvite 走官方 startDirectChat。
        builder: (_) => AddFriendScreen(homeserver: homeserver, client: widget.client),
      ),
    );
  }

  Uri? _safeAvatar(Room room) {
    try {
      return room.avatar;
    } catch (_) {
      return null;
    }
  }

  /// Issues「增加隱藏／刪除對話」：隱藏＝本機 AppSettings.hidden_rooms；
  /// 對話從主列表消失，收合區可取消隱藏（資料不動伺服器）。
  Future<void> _hideRoom(Room room) async {
    try {
      await AppSettings.hideRoom(room.id);
      if (!mounted) return;
      setState(() {
        _hidden = {..._hidden, room.id};
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已隱藏「${_roomTitle(room)}」'), // 文案草案
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失敗：$e')),
        );
      }
    }
  }

  Future<void> _unhideRoom(Room room) async {
    try {
      await AppSettings.unhideRoom(room.id);
      if (!mounted) return;
      setState(() {
        _hidden = _hidden.where((id) => id != room.id).toSet();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失敗：$e')),
        );
      }
    }
  }

  /// 刪除對話＝官方 `Room.leave()`（退出）＋官方 `Room.forget()`
  ///（memory 房間自塵 room list）。退出為不可逆 server 操作 → 先確認。
  Future<void> _deleteRoom(Room room) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('刪除「${_roomTitle(room)}」？'), // 文案草案
        content: const Text('這會退出聊天室並讓本裝置不再顯示該對話（伺服器端）。\n' '此操作無法在本裝置復原。'), // 文案草案
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await room.leave();
      try {
        await room.forget();
      } catch (_) {
        // forget 失敗（例如需先完成 leave 同步）→ 下次 _load 過濾仍正確。
      }
      if (mounted) {
        setState(() => _rooms = _rooms.where((r) => r.id != room.id).toList());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('刪除失敗：$e')),
        );
      }
    }
  }

  Widget _buildRoomTile(Room room) {
    final last = room.lastEvent;
    final preview = _roomPreview(room, last);
    // 批次 D：未讀 = 伺服器通知計數 或 手動標記未讀（SDK 官方
    // `Room.isUnread`：notificationCount > 0 || markedUnread）。
    final unread = room.isUnread;
    final unreadCount = room.notificationCount;
    final muted = room.pushRuleState != PushRuleState.notify;
    // 批次 III-c（人類回報「好友邀請無法接收」）：受邀房間不再直接開
    // ChatScreen（受邀 membership 的 timeline 不可靠），改跳接受／拒絕流程。
    final isInvite = room.membership == Membership.invite;
    return ListTile(
      leading: _RoomAvatar(
        title: _roomTitle(room),
        avatar: room.isDirectChat ? null : _safeAvatar(room),
        client: widget.client,
      ),
      title: Text(_roomTitle(room)),
      onLongPress: () async {
        final action = await showModalBottomSheet<String>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(muted ? Icons.notifications : Icons.notifications_off),
                  title: Text(muted ? '取消靜音' : '靜音'), // 草案文案
                  onTap: () => Navigator.pop(ctx, 'mute'),
                ),
                ListTile(
                  leading: Icon(_pinned.contains(room.id) ? Icons.push_pin : Icons.push_pin_outlined),
                  title: Text(_pinned.contains(room.id) ? '取消釘選' : '釘選'), // 草案文案
                  onTap: () => Navigator.pop(ctx, 'pin'),
                ),
                // 未讀/已讀**互斥**（人類回饋 2026-11-03「未讀訊息不應出現
                // 『標記為未讀』」）：未讀 → 只顯示「標記為已讀」（官方
                // `setReadMarker`＋`markUnread(false)`）；已讀 → 只顯示
                // 「標記為未讀」（官方 `Room.markUnread(true)`）。
                ListTile(
                  leading: Icon(room.isUnread
                      ? Icons.mark_chat_read_outlined
                      : Icons.mark_chat_unread_outlined),
                  title: Text(room.isUnread ? '標記為已讀' : '標記為未讀'), // 草案文案
                  onTap: () => Navigator.pop(ctx, room.isUnread ? 'read' : 'unread'),
                ),
                // Issues「增加隱藏／刪除對話」：隱藏＝本機過濾；刪除＝官方
                // `Room.leave`＋`Room.forget`（伺服器端收回，需確認）。
                ListTile(
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: const Text('隱藏對話'), // 草案文案
                  onTap: () => Navigator.pop(ctx, 'hide'),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('刪除對話'), // 草案文案
                  onTap: () => Navigator.pop(ctx, 'delete'),
                ),
              ],
            ),
          ),
        );
        if (action == 'read') {
          try {
            // 已讀動作官方等價（Room.lastEvent 涵蓋最新事件）：setReadMarker
            //（receipt/m_read 同 event id）＋ 清掉手動未讀旗標（markUnread(false)
            // 官方：unread == markedUnread 時 no-op，不會丟錯）。
            final target = room.lastEvent?.eventId;
            if (target != null) {
              await room.setReadMarker(target, mRead: target);
            }
            await room.markUnread(false);
            if (mounted) setState(() {});
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('操作失敗：$e')),
              );
            }
          }
        }
        if (action == 'hide') {
          await _hideRoom(room);
        }
        if (action == 'delete') {
          await _deleteRoom(room);
        }
        if (action == 'unread') {
          try {
            await room.markUnread(true);
            if (mounted) setState(() {});
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('操作失敗：$e')),
              );
            }
          }
        }
        if (action == 'mute') {
          final newState = muted ? PushRuleState.notify : PushRuleState.dontNotify;
          try {
            await room.setPushRuleState(newState);
            if (mounted) setState(() {});
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('操作失敗：$e')));
          }
        } else if (action == 'pin') {
          try {
            if (_pinned.contains(room.id)) {
              await _pinnedStore?.unpin(room.id);
            } else {
              await _pinnedStore?.pin(room.id);
            }
            _pinned = await _pinnedStore?.loadLocal() ?? _pinned;
            // 釘選置頂根因：列表只在整批重載（changed）時才排序；釘選／取消
            // 釘選只更新 `_pinned` 後 `setState(() {})`，`_rooms` 順序不變 →
            // 釘選房間留在原地。此處立即重排序（草案行為：釘選即跳最上方）。
            if (mounted) {
              setState(_sortRooms);
            }
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('操作失敗：$e')));
          }
        }
      },
      subtitle: isInvite
          // 批次 III-c：受邀房間明確顯示邀請狀態（點按 → 接受／拒絕流程）。
          ? const Text('邀請中（點按處理）') // 文案草案
          : Text(
              preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_formatRoomTime(room), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_pinned.contains(room.id)) ...[
                Icon(Icons.push_pin, size: 14, color: Theme.of(context).colorScheme.outline),
                const SizedBox(width: 4),
              ],
              if (muted) ...[
                Icon(
                  Icons.notifications_off,
                  size: 14,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(width: 4),
              ],
              // 未讀徽章：SDK 官方（notificationCount ＋ account data
              // m.marked_unread）；點數＝手動標記未讀。
              if (unread) _UnreadBadge(count: unreadCount, dotWhenZero: true),
            ],
          ),
        ],
      ),
      onTap: isInvite && widget.openRoom == null
          ? () => unawaited(_showInviteDialog(room))
          : () => (widget.openRoom ?? _defaultOpenRoom)(context, room),
    );
  }

  /// 批次 III-c：受邀聊天室 → 接受／拒絕（官方 `Room.join`／`Room.leave`；
  /// 無自製協定邏輯）。接受後開啟 ChatScreen（草案流程）。
  Future<void> _showInviteDialog(Room room) async {
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('加入「${_roomTitle(room)}」？'), // 文案草案
        content: const Text('你已被邀請加入此聊天室。'), // 文案草案
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'decline'),
            child: const Text('拒絕'), // 文案草案（官方 leave）
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'accept'),
            child: const Text('接受'), // 文案草案（官方 join）
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    try {
      if (action == 'accept') {
        await room.join();
        await _load();
        if (!mounted) return;
        _defaultOpenRoom(context, room);
      } else {
        await room.leave();
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 列表時間：今天 → HH:mm；其他 → MM/DD／YYYY/MM/DD（time_format.dart）。
  String _formatRoomTime(Room room) {
    return formatListTime(room.latestEventReceivedTime);
  }

  /// 最近事件預覽（相簿首頁預覽文案）；無事件 → 空。
  /// 批次 E：投票事件（unstable/stable 雙前綴）顯示為「投票」而非
  /// SDK fallback 的「Unknown message format of type …」（人類 2026-11-01 實測回報）。
  String _roomPreview(Room room, Event? last) {
    if (last == null) {
      return '';
    }
    if (kPollStartTypes.contains(last.type)) {
      return '投票'; // 文案草案
    }
    if (kPollEndTypes.contains(last.type)) {
      return '投票已結束'; // 文案草案
    }
    switch (last.type) {
      case EventTypes.Message:
        return last.body; // msgtype 的預覽後綴（如 [圖片]）待人類定稿
      case EventTypes.Encrypted:
        return '[加密訊息]'; // 與聊天室占位一致
      default:
        return last.body;
    }
  }

  void _defaultOpenRoom(BuildContext context, Room room) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(room: room, callManager: widget.callManager),
      ),
    );
  }

  // 顯示名稱：房間名 → 回退至 ID。displayname 計算（hero users 等）待定稿。
  String _roomTitle(Room room) {
    // Issues「私人聊天室無法顯示使用者名稱」：`room.name`（m.room.name）
    // 一對一房間通常為空 → 舊實作顯示 `!roomId`。改 SDK 官方
    // `getLocalizedDisplayname()`（room.dart L228：name → canonicalAlias →
    // directChatMatrixID／heroes 成員名），失敗再退回舊行為。
    try {
      final display = room.getLocalizedDisplayname();
      // SDK 對「無名稱、無成員資訊」的房間回官方 MatrixDefaultLocalizations
      // 的 'Empty chat'（無法代表任何房間）→ 退回 room.id；有顯示名
      //（含 direct chat 成員名）時直接採用。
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
}

/// 房間頭像圓：有 avatar URL 時載入圖片，否則顯示首字。
class _RoomAvatar extends StatelessWidget {
  const _RoomAvatar({required this.title, this.avatar, required this.client});

  final String title;
  final Uri? avatar;
  final Client client;

  @override
  Widget build(BuildContext context) {
    final first = title.runes.isEmpty ? null : String.fromCharCode(title.runes.first);
    // direct chat 的 avatar 需 db（測試環境未初始化），以首字 fallback。
    Uri? safeAvatar;
    if (avatar != null) {
      try {
        safeAvatar = avatar;
      } catch (_) {
        safeAvatar = null;
      }
    }
    if (safeAvatar == null) {
      return CircleAvatar(child: Text(first ?? '?'));
    }
    return FutureBuilder<(Uri, bool)>(
      future: () async {
        final uri = await safeAvatar!.getThumbnailUri(client, width: 96, height: 96);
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

/// 未讀徽章（草案，待人類設計定稿）。
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count, this.dotWhenZero = false});

  final int count;

  /// 批次 D：手動標記未讀（account data `m.marked_unread`）時總數可能為 0
  /// ——此時渲染圓點（無數字）。
  final bool dotWhenZero;

  @override
  Widget build(BuildContext context) {
    // 無寫死寬度：以數字內容決定寬度（Container 僅設定基本 padding）。
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : (count > 0 ? '$count' : (dotWhenZero ? '•' : '')),
        style: TextStyle(
          fontSize: 11,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
      ),
    );
  }
}
