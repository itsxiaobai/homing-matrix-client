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

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, required this.client, this.loadRooms, this.openRoom, this.onLogout, this.recoverEncryption, this.callManager});

  final Client client;
  final RoomsLoader? loadRooms;
  final RoomOpener? openRoom;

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
    // 僅在房間列表實際變更時更新，避免 sync 觸發的重複 rebuild。
    final changed = _rooms.length != rooms.length ||
        (rooms.isNotEmpty && _rooms.isNotEmpty && _rooms.first.id != rooms.first.id);
    if (changed) {
      try {
        _pinned = await _pinnedStore?.sync() ?? _pinned;
      } catch (_) {}
      rooms.sort((a, b) {
        final ap = _pinned.contains(a.id);
        final bp = _pinned.contains(b.id);
        if (ap != bp) return ap ? -1 : 1;
        return b.latestEventReceivedTime.compareTo(a.latestEventReceivedTime);
      });
      if (mounted) {
        setState(() {
          _loading = false;
          _rooms = rooms;
        });
      }
    } else {
      if (mounted && _loading) setState(() => _loading = false);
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
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('關閉'),
          ),
        ],
      ),
    );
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
            _search.isEmpty ||
            _roomTitle(r).contains(_search) ||
            r.id.contains(_search))
        .toList();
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
                      hintText: '搜尋對話',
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
                              for (final room in filtered.where((r) => r.isSpace)) _buildRoomTile(room),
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
                        ],
                      ),
          ),
        ],
      ),
    );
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
      final resp = await widget.client.queryPublicRooms();
      if (!mounted) return;
      final rooms = resp.chunk;
      if (rooms.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('沒有公開聊天室')));
        return;
      }
      final selected = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('選擇公開聊天室'), // 草案文案
          children: [
            for (final r in rooms)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, r.roomId),
                child: Text(r.name ?? r.roomId),
              ),
          ],
        ),
      );
      if (selected == null) return;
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
        builder: (_) => AddFriendScreen(homeserver: homeserver),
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

  Widget _buildRoomTile(Room room) {
    final last = room.lastEvent;
    final preview = _roomPreview(room, last);
    // 批次 D：未讀 = 伺服器通知計數 或 手動標記未讀（SDK 官方
    // `Room.isUnread`：notificationCount > 0 || markedUnread）。
    final unread = room.isUnread;
    final unreadCount = room.notificationCount;
    final muted = room.pushRuleState != PushRuleState.notify;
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
                ListTile(
                  // 批次 D：讀取狀態管理（人類目標 5）——手動標記回未讀。
                  // SDK 官方 `Room.markUnread(true)`（account data m.marked_unread）。
                  leading: const Icon(Icons.mark_chat_unread_outlined),
                  title: const Text('標記為未讀'), // 草案文案
                  onTap: () => Navigator.pop(ctx, 'unread'),
                ),
              ],
            ),
          ),
        );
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
            if (mounted) setState(() {});
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('操作失敗：$e')));
          }
        }
      },
      subtitle: Text(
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
      onTap: () => (widget.openRoom ?? _defaultOpenRoom)(context, room),
    );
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
    final name = room.name;
    return name.isNotEmpty ? name : room.id;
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
