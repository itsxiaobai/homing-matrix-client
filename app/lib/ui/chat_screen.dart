// 任務：Phase 1 / 1.4 — 一對一訊息骨架（草案，待人類設計）
// 依 AGENTS.md UI 規則：無樣式／最小樣式、不寫死寬度、文案與版面待定稿。
// 2026-10-31（人類批准）：加入圖片渲染（SDK 官方媒體 API）與未解密事件占位；
// 2026-11-01（2.8 bugfix）：圖片／影片上傳改用背景 isolate 預處理（SDK 官方 API），
//   並顯示「上傳中」進度橫幅；單檔大小上限改由伺服器 m.upload.size 回報判斷
//   （matrix.org 有限制→檢查；self-host 無設定→不限制）。
// 2026-11-01（UI 重構，人類 LINE_ref 標註）：LINE 版位—泡＋頭像＋時間戳、
//   日期分隔、「已讀」（SDK 官方 receipts，僅顯示既有資料）、
//   底部輸入列 ＋／相機(image_picker，人類批准)／圖片／輸入框(表情)／mic( disabled，
//   語音訊息不在藍圖)；滑到底鈕；頂列＝返回＋標題＋搜尋＋選單（通話／行事曆不做：
//   VoIP 未進藍圖）。
//
// 2026-11-01（批次 E，人類 4 項回饋；依賴與方向經 question 批准）：
//   頭像顯示（房間 m.room.member state 的 avatar_url，Room.getState 純記憶體）、
//   長按訊息動作（反應/回覆/複製/檢舉/分享至外部）＋左右滑動以回覆、
//   投票接收 dual 讀 stable m.poll.*＋unstable（lib/poll_compat.dart）、
//   RING 端結束投票補 org.matrix.msc1767.text fallback（Element X 行為待實機複測）。
// ⚠️ 加密邊界（依 AGENTS.md，人類決定 2026-10-31：加密協議採 Matrix 官方機制）：
// * 本檔**不寫任何加密／金鑰程式碼**。訊息送出一律呼叫 SDK 的
//   `Room.sendTextEvent`；房間為加密房時，SDK 依 Matrix 官方規格
//   （vodozemac／Megolm）自動加密，App 端不介入。
// * 金鑰備份／裝置驗證屬任務 1.5，本檔不處理。
import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData;
import 'package:image_picker/image_picker.dart';
import 'package:matrix/matrix.dart';
import 'package:share_plus/share_plus.dart';

import '../app_settings.dart';
import '../media_upload.dart';
import '../offline_queue.dart';
import '../poll_compat.dart';
import '../voip/call_manager.dart';
import 'block_user_screen.dart';
import 'call_screen.dart';
import 'emoji_panel.dart';
import 'group_call_screen.dart';
import 'image_preview_screen.dart';
import 'livekit_call_screen.dart';
import 'poll_create_screen.dart';
import 'group_chat_manage_screen.dart';
import 'message_search_screen.dart';
import 'report_user_screen.dart';
import 'time_format.dart';

/// 訊息的展示資料（與 SDK Event 解耦，供 widget 測試注入）。
class ChatMessageView {
  const ChatMessageView({
    required this.sender,
    required this.body,
    this.sentAt,
    this.eventId,
    this.isImage = false,
    this.isPoll = false,
    this.event,
  });

  final String sender;
  final String body;
  final DateTime? sentAt;

  /// 最後（最新）訊息的事件 ID；用於已讀標記。可為 null（例如測試注入）。
  final String? eventId;

  /// 該訊息是否為圖片附件（m.image）。
  final bool isImage;

  /// 該訊息是否為**投票開始事件**（SDK msc_3381_polls 的 startType）。
  /// 批次 D：投票卡片（草案）。
  final bool isPoll;

  /// 原始 SDK 事件（僅 SDK 來源訊息；測試注入可為 null）。
  /// 此欄位僅供**官方媒體 API**（`Event.downloadAndDecryptAttachment`）與
  /// **官方 receipts**（`Event.receipts`）使用；本檔不寫任何加密／解密邏輯，
  /// 附件解密由 SDK 官方路徑處理。
  final Event? event;
}

/// 載入訊息的抽象（供測試注入；預設從 SDK Timeline 取文字訊息）。
typedef ChatMessagesLoader = Future<List<ChatMessageView>> Function(Room room);

/// 送出訊息的抽象（供測試注入；預設 `Room.sendTextEvent`，加密由 SDK 處理）。
typedef ChatMessageSender = Future<void> Function(Room room, String text);

/// 已讀標記的抽象（供測試注入；預設呼叫 `Room.setReadMarker`）。
/// read receipts 規則：sentAt 之後只考慮最新一條文字訊息。
/// 注意：本任務（1.6）僅提供 skeleton（標記 read marker），不做多裝置 reconciliation。
typedef ChatMessageReader = Future<void> Function(Room room, ChatMessageView message);

/// 相機拍照抽象（供測試注入；預設 image_picker 系統相機）。
typedef CameraPicker = Future<XFile?> Function();

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.room,
    this.loadMessages,
    this.sendMessage,
    this.markRead,
    this.pickCamera,
    this.callManager,
  });

  final Room room;
  final ChatMessagesLoader? loadMessages;
  final ChatMessageSender? sendMessage;
  final ChatMessageReader? markRead;
  final CameraPicker? pickCamera;

  /// 通話管理（P2.15 提案）。非 null 且 isSupported 時，頂列顯示通話鈕。
  /// 測試可注入 null（預設）以避免初始化 WebRTC 平台層。
  final CallManager? callManager;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  /// P2.15：通話入口可用（注入 manager 且初始化成功且一對一聊天）。
  bool get _callsAvailable =>
      widget.callManager != null && widget.room.isDirectChat;

  /// 撥打進行中（避免重複點按）。
  bool _calling = false;

  /// 聊天室背景（hex 色碼；null = 預設）。
  String? _roomBackground;


  List<ChatMessageView> _messages = const [];
  String? _message; // 錯誤訊息
  bool _loading = true;
  bool _sending = false;

  /// 批次 D：訊息 timeline（**複用同一實例**，不再每次 _load 重建——
  /// SDK Timeline 保留已抓的歷史窗口；重複 `room.getTimeline()` 亦會多次訂閱）。
  /// 僅在預設 loader（無注入）時使用；測試注入 loader 不建立。
  Timeline? _timeline;

  /// 「載入更早訊息」進行中（批次 D：歷史訊息分頁；手動按鈕觸發，非無限滾動）。
  bool _historyLoading = false;

  /// 批次 E：正在回覆的訊息（滑動／長按選單進入；null = 一般輸入）。
  ChatMessageView? _replyTo;

  /// 顯示「載入更早訊息」按鈕（批次 D）：僅在預設 loader、且 SDK 官方
  /// `Timeline.canRequestHistory` 為 true 時。
  bool get _historyButtonVisible =>
      widget.loadMessages == null &&
      _timeline != null &&
      _timeline!.canRequestHistory &&
      _messages.isNotEmpty;

  // UI 重構：表情面板開關。
  bool _emojiOpen = false;

  // UI 重構：可捲動列表是否距底部遠（→ 顯示「滑到底」鈕）。
  bool _showScrollDown = false;

  // 2.8 bugfix：上傳狀態（背景 isolate 預處理 + 上傳）進度橫幅。
  bool _uploading = false;
  int _uploadIndex = 0;
  int _uploadTotal = 0;
  String _uploadName = '';
  String _uploadStage = '';
  DateTime? _uploadStartedAt;
  Duration _uploadElapsed = Duration.zero;
  Timer? _uploadTimer;
  int _batchOk = 0;
  int _batchTooBig = 0;
  int _batchFail = 0;

  /// 圖片縮圖的官方載入（Event.downloadAndDecryptAttachment）快取：
  /// 以 eventId 為鍵；future 只建立一次，tile 重建不重抓。
  final Map<String, Future<MatrixFile?>> _imageLoaders = {};

  StreamSubscription<dynamic>? _syncSub;
  Timer? _reloadTimer;
  String? _lastReadEventId;
  String? _lastRoomEventId;

  /// 官方 SDK 媒體 API：縮圖（加密房時 SDK 走官方解密路徑；本檔零加密邏輯）。
  /// 失敗（引擎未啟／網路）回 null，tile 顯示文字占位。
  Future<MatrixFile?> _loadImage(ChatMessageView m) {
    final event = m.event;
    final id = m.eventId ?? 'self_${m.sentAt?.toIso8601String()}';
    if (event == null) {
      _imageLoaders[id] ??= Future<MatrixFile?>.value(null);
      return _imageLoaders[id]!;
    }
    return _imageLoaders[id] ??= () async {
      try {
        return await event.downloadAndDecryptAttachment(getThumbnail: true);
      } catch (_) {
        return null;
      }
    }();
  }

  @override
  void initState() {
    super.initState();
    AppSettings.getRoomBackground(widget.room.id).then((v) {
      if (mounted) setState(() => _roomBackground = v);
    }).catchError((_) {
      // 測試環境／無 sqflite 時不出錯（預設背景）。
    });
    _syncSub = widget.room.client.onSync.stream.listen((_) {
      // 僅在房間的最後事件變更時才重新載入，避免無意義的 reload。
      final last = widget.room.lastEvent;
      if (last?.eventId != _lastRoomEventId) {
        _lastRoomEventId = last?.eventId;
        _scheduleReload();
      }
    });
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    _syncSub?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    _uploadTimer?.cancel();
    super.dispose();
  }

  void _scheduleReload() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) unawaited(_load());
    });
  }

  void _onScroll() {
    final position = _scrollController.position;
    final atBottom =
        position.maxScrollExtent - _scrollController.offset < 120;
    // 距底部遠（非 atBottom）→ 顯示「滑到底」鈕。
    final show = !atBottom;
    if (show != _showScrollDown) {
      setState(() => _showScrollDown = show);
    }
  }

  /// 預設訊息載入：SDK Timeline 中的文字訊息（m.text）、圖片（m.image）、
  /// 檔案（m.file）、影片（m.video）、音訊（m.audio），以及**未能解密**的訊息
  /// （顯示占位，不悄悄丟掉）。解密由 SDK 官方引擎處理。
  Future<List<ChatMessageView>> _defaultLoadMessages(Room room) async {
    // 批次 D：**複用同一 Timeline 實例**（requestHistory 抓的歷史保留在內；
    // 每次重建會丟掉已抓的歷史窗口，也是「過去訊息消失」的 UI 端根因）。
    final current = _timeline;
    if (current != null && current.room.id == room.id) {
      // reuse
    } else {
      _timeline = await room.getTimeline();
    }
    final timeline = _timeline!;
    final plain = timeline.events.where(
      (e) =>
          e.type == EventTypes.Message &&
          (e.messageType == 'm.text' ||
              e.messageType == 'm.image' ||
              e.messageType == 'm.file' ||
              e.messageType == 'm.video' ||
              e.messageType == 'm.audio'),
    );
    // SDK 官方行為：解密失敗的事件 type 為 'm.room.encrypted'
    // （msgtype 'm.bad.encrypted' 或未解密的原始 payload）→ 顯示占位。
    final undecrypted = timeline.events.where(
      (e) => e.type == EventTypes.Encrypted,
    );
    // 批次 E：投票事件 dual 前綴（unstable SDK 官方＋stable，接收相容）。
    final polls = timeline.events.where(
      (e) => kPollStartTypes.contains(e.type),
    );
    // 已結束的投票（end 事件 dual 前綴；reference relation 指向 start event id）。
    final endedPollIds = {
      for (final e in timeline.events.where((e) => kPollEndTypes.contains(e.type)))
        // SDK content 的 m.relates_to.event_id；用原始 json 讀（官方欄位）。
        (e.content['m.relates_to'] as Map<String, dynamic>?)?['event_id'] as String?,
    }.whereType<String>().toSet();
    final combined = [...undecrypted, ...plain, ...polls];
    return [
      for (final event in combined.reversed)
        ChatMessageView(
          sender: event.senderId,
          body: event.type == EventTypes.Encrypted
              ? '[加密訊息：無法解密]'
              : kPollStartTypes.contains(event.type)
                  ? '[投票]' // 文案草案（SDK event.body 對未知型別回 Unknown… 不宜露出）
                  : event.body,
          sentAt: event.originServerTs,
          eventId: event.eventId,
          isImage: event.type == EventTypes.Message &&
              event.messageType == 'm.image',
          isPoll: kPollStartTypes.contains(event.type) &&
              !endedPollIds.contains(event.eventId),
          event: event,
        ),
    ];
  }

  /// 批次 D：載入更早訊息（SDK 官方 `Timeline.requestHistory`）。
  /// 手動按鈕觸發，**非**自動無限滾動（藍圖禁止無限滾動資訊流；
  /// 聊天歷史分頁為使用者明確要求行為）。頂部插入訊息時保持視覺不移動。
  Future<void> _requestHistory() async {
    final timeline = _timeline;
    if (timeline == null || _historyLoading || widget.loadMessages != null) {
      // 注入 loader 的測試環境無 timeline（分頁按鈕不顯示）。
      return;
    }
    setState(() => _historyLoading = true);
    final double prevOffset;
    final double prevMax;
    if (_scrollController.hasClients) {
      prevOffset = _scrollController.offset;
      prevMax = _scrollController.position.maxScrollExtent;
    } else {
      // 無 clients 時無法量測；仍載入（frame 後無補償）。
      prevOffset = -1;
      prevMax = -1;
    }
    try {
      await timeline.requestHistory(historyCount: 50);
      final messages = await _defaultLoadMessages(widget.room);
      if (mounted) {
        setState(() {
          _messages = messages;
          _historyLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (prevOffset >= 0 && _scrollController.hasClients) {
            final delta = _scrollController.position.maxScrollExtent - prevMax;
            _scrollController.jumpTo((prevOffset + delta)
                .clamp(0.0, _scrollController.position.maxScrollExtent));
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _historyLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法載入更早訊息：$e')), // 文案草案
        );
      }
    }
  }

  Future<void> _load() async {
    if (!mounted) {
      return;
    }
    final hadMessages = _messages.isNotEmpty;
    if (!hadMessages) {
      setState(() {
        _loading = true;
        _message = null;
      });
    }
    List<ChatMessageView> messages;
    try {
      messages = await (widget.loadMessages ?? _defaultLoadMessages)(
        widget.room,
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _message = '無法載入訊息：請檢查網路';
      });
      return;
    }
    if (!mounted) {
      return;
    }
    // 僅在訊息實際變更時更新，避免重複 setState 造成畫面閃爍。
    final changed = _messages.length != messages.length ||
        (_messages.isNotEmpty && messages.isNotEmpty && _messages.last.eventId != messages.last.eventId);
    if (changed && mounted) {
      setState(() {
        _loading = false;
        _messages = messages;
      });
    } else if (mounted && _loading) {
      // 訊息未變但剛 mount（例如注入 loader 回空列表）→ 只需解除 spinner 一次。
      setState(() => _loading = false);
    }

    // 已讀標記（1.6 skeleton）：最新文字訊息有 eventId 時，呼叫 SDK read marker。
    // App 不實作重複/聚合 receipt，避免 metadata 過載。錯誤不阻 UI、不顯示。
    final latest = messages.isEmpty ? null : messages.last;
    final latestId = latest?.eventId;
    if (latest != null && latestId != null && latestId != _lastReadEventId) {
      _lastReadEventId = latestId;
      try {
        await (widget.markRead ??
                (r, m) => r.setReadMarker(m.eventId!))(widget.room, latest);
      } catch (_) {
        // 網路/SDK 錯誤；UI 不顯示（避免洗版）。
      }
    }
    // 置底（最新訊息）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  // ── 批次 D：圖片全屏預覽（草案）───────────────────────────────────────

  /// 點擊聊天圖片 → 全屏預覽（ImagePreviewScreen）。縮圖先帶入顯示，
  /// 全尺寸由 preview 內以 SDK 官方 API 載入。
  Future<void> _openImagePreview(ChatMessageView m, Uint8List? bytes) async {
    final event = m.event;
    if (event == null) {
      return;
    }
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => ImagePreviewScreen(event: event, initialBytes: bytes),
      ),
    );
  }

  // ── 附件（UI 重構後入口：＋／相機／圖片）──────────────────────────────

  /// 開啟附件面板（草案）：相簿（多選媒體）／檔案（m.file）。
  Future<void> _showAttachPicker() async {
    if (_uploading) {
      return;
    }
    // 批次 G（人類批准）：輸入列附件改單一「＋」→ 選單三項（相機／照片／檔案）。
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('相機'), // 文案草案
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('照片／影片'), // 文案草案
              onTap: () => Navigator.of(ctx).pop('media'),
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: const Text('檔案'), // 文案草案
              onTap: () => Navigator.of(ctx).pop('file'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) {
      return;
    }
    switch (action) {
      case 'camera':
        await _onCamera();
      case 'media':
        await _startAttach(FileType.media);
      case 'file':
        await _startAttach(FileType.any);
    }
  }

  /// 附件主流程：選檔 → 逐檔背景處理 → sendFileEvent（官方 API）。
  Future<void> _startAttach(FileType type) async {
    if (_uploading) {
      return;
    }
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(type: type);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('選取失敗：$e')),
        );
      }
      return;
    }
    if (picked.isEmpty || !mounted) {
      return;
    }
    _beginUpload(picked.length);
    for (var i = 0; i < picked.length; i++) {
      final pf = picked[i];
      _updateUpload(index: i + 1, name: pf.name, stage: '讀取中');
      try {
        final bytes = await pf.readAsBytes();
        await _sendOne(bytes, pf.name);
      } catch (_) {
        _batchFail++;
      }
    }
    _finishBatch();
  }

  /// 相機拍照（image_picker，人類批准 2026-11-01）→ 附件流程同上。
  Future<void> _onCamera() async {
    if (_uploading) {
      return;
    }
    XFile? shot;
    try {
      shot = await (widget.pickCamera ??
          () => ImagePicker().pickImage(source: ImageSource.camera))();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('相機失敗：$e')),
        );
      }
      return;
    }
    if (shot == null || !mounted) {
      return;
    }
    _beginUpload(1);
    _updateUpload(index: 1, name: shot.name, stage: '讀取中');
    try {
      final bytes = await shot.readAsBytes();
      await _sendOne(bytes, shot.name);
    } catch (_) {
      _batchFail++;
    }
    _finishBatch();
  }

  /// 逐檔送出（官方 sendFileEvent；加密由 SDK 官方 sendFileEvent 內部處理）。
  Future<void> _sendOne(Uint8List bytes, String name) async {
    // 2.8 bugfix：大小上限改由伺服器 m.upload.size 回報判斷
    // （matrix.org 有限制→檢查；self-host 無設定→null→不限制）。
    final limit = await _serverUploadLimit();
    if (limit != null && bytes.lengthInBytes > limit) {
      _batchTooBig++;
      return;
    }

    final isImage = isImageFileName(name);
    final isVideo = isVideoFileName(name);
    ImagePreparation? imagePrep;
    if (isImage) {
      _updateUpload(index: _uploadIndex, name: name, stage: '處理圖片');
      imagePrep = await prepareImageInBackground(bytes: bytes, name: name);
    }

    // 加密交給 SDK 官方 sendFileEvent 內部處理（file.encrypt()）；
    // 不在背景 isolate 預加密，避免 vodozemac Rust binding 在 isolate
    // 中未初始化導致失敗。我們的 Upload*File 若無 preEncrypted 會
    // fallback 到 SDK 官方 encryptFile。
    EncryptedFile? encrypted;

    _updateUpload(index: _uploadIndex, name: name, stage: '上傳中');
    final file = buildUploadFile(
      bytes: bytes,
      name: name,
      isImage: isImage,
      isVideo: isVideo,
      image: imagePrep,
      encrypted: encrypted,
    );
    try {
      await widget.room.sendFileEvent(file, thumbnail: imagePrep?.thumbnail);
      _batchOk++;
    } on FileTooBigMatrixException {
      _batchTooBig++;
    }
  }

  /// 伺服器上傳大小上限（m.upload.size）；查詢失敗回 null（不擋，交給 SDK 檢查）。
  Future<int?> _serverUploadLimit() async {
    try {
      final config = await widget.room.client.getConfig();
      final max = config.mUploadSize;
      if (max == null || max <= 0) {
        return null;
      }
      return max;
    } catch (_) {
      return null;
    }
  }

  void _beginUpload(int total) {
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }
      final started = _uploadStartedAt;
      if (started == null) {
        return;
      }
      setState(() {
        _uploadElapsed = DateTime.now().difference(started);
      });
    });
    if (mounted) {
      setState(() {
        _uploading = true;
        _uploadIndex = 0;
        _uploadTotal = total;
        _uploadName = '';
        _uploadStage = '準備中';
        _uploadStartedAt = DateTime.now();
        _uploadElapsed = Duration.zero;
        _batchOk = 0;
        _batchTooBig = 0;
        _batchFail = 0;
      });
    }
  }

  void _updateUpload({required int index, required String name, required String stage}) {
    if (!mounted) {
      return;
    }
    setState(() {
      _uploadIndex = index;
      _uploadName = name;
      _uploadStage = stage;
    });
  }

  void _finishBatch() {
    _endUpload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已送出 $_batchOk 個附件'
            '${_batchTooBig > 0 ? "，$_batchTooBig 個超過伺服器上限" : ""}'
            '${_batchFail > 0 ? "，$_batchFail 個失敗" : ""}',
          ),
        ),
      );
    }
    if (mounted) {
      unawaited(_load());
    }
  }

  void _endUpload() {
    _uploadTimer?.cancel();
    _uploadTimer = null;
    if (!mounted) {
      return;
    }
    setState(() {
      _uploading = false;
      _uploadStage = '';
      _uploadName = '';
      _uploadStartedAt = null;
      _uploadElapsed = Duration.zero;
    });
  }

  String _formatUploadElapsed() {
    final e = _uploadElapsed;
    final m = e.inMinutes.toString().padLeft(2, '0');
    final s = (e.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _onSend() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending) {
      return;
    }
    // 批次 E：回覆狀態（滑動／長按選單進入）。注入 loader（測試）時
    // 退回一般送出，維持既有測試契約。
    final reply = _replyTo;
    setState(() {
      _sending = true;
      _message = null;
    });

    String? error;
    try {
      // 加密（若房間啟用）由 SDK 依 Matrix 官方機制處理；此處只呼叫 SDK API。
      if (reply != null && reply.event != null && widget.sendMessage == null) {
        // SDK 官方：回覆以 m.in_reply_to（Event.getReplyEvent 為讀側）。
        await widget.room.sendTextEvent(text, inReplyTo: reply.event);
      } else {
        await (widget.sendMessage ?? (room, t) => room.sendTextEvent(t))(
          widget.room,
          text,
        );
      }
      // 樂觀更新：先顯示，再背景對帳（提升 perceived 速度）。
      if (mounted) {
        setState(() {
          _messages = [
            ..._messages,
            ChatMessageView(
              sender: widget.room.client.userID ?? '',
              body: text,
              sentAt: DateTime.now(),
            ),
          ];
        });
      }
    } catch (_) {
      error = '送出失敗：已排入離線佇列';
      try {
        await OfflineQueue.enqueue(widget.room.id, text);
      } catch (_) {}
    }
    _inputController.clear();
    if (mounted) {
      setState(() {
        _sending = false;
        _message = error;
        _replyTo = null; // 送出後解除回覆狀態
      });
    }
    // 背景對帳（不阻擋 UI）；失敗時保留錯誤訊息，不被 _load 清掉。
    if (error == null) {
      unawaited(_load());
    }
  }

  // ── UI：頂列選單（LINE_ref 標註位置；通話／行事曆不做）────────────────

  void _openRoomMenu() {
    final directPartner = widget.room.directChatMatrixID;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.wallpaper),
              title: const Text('設定聊天室背景'), // 草案文案
              onTap: () async {
                Navigator.of(ctx).pop();
                final color = await showDialog<Color>(
                  context: context,
                  builder: (c) => SimpleDialog(
                    title: const Text('選擇背景色'),
                    children: [
                      for (final entry in const {
                        '預設': null,
                        '蜜桃': 0xFFFFBD9F,
                        '薄荷': 0xFF9FE7C8,
                        '薰衣草': 0xFFC9B6E4,
                        '天空': 0xFF9FC9E7,
                        '深灰': 0xFF303030,
                      }.entries)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(c, entry.value == null ? null : Color(entry.value! | 0xFF000000)),
                          child: Text(entry.key),
                        ),
                    ],
                  ),
                );
                if (color == null) {
                  await AppSettings.clearRoomBackground(widget.room.id);
                  if (mounted) setState(() => _roomBackground = null);
                } else {
                  final hex = color.value.toRadixString(16).padLeft(8, '0');
                  await AppSettings.setRoomBackground(widget.room.id, '#$hex');
                  if (mounted) setState(() => _roomBackground = '#$hex');
                }
              },
            ),
            if (directPartner != null) ...[
              ListTile(
                leading: const Icon(Icons.block),
                title: const Text('封鎖使用者'), // 1.9（SDK 官方 ignore API）
                onTap: () {
                  Navigator.of(ctx).pop();
                  final client = widget.room.client;
                  unawaited(Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BlockUserScreen(
                        block: (_) => client.ignoreUser(directPartner),
                        unblock: (_) => client.unignoreUser(directPartner),
                        listBlocked: () async => client.ignoredUsers,
                      ),
                    ),
                  ));
                },
              ),
              ListTile(
                leading: const Icon(Icons.report_outlined),
                title: const Text('檢舉'), // 1.9a
                onTap: () {
                  Navigator.of(ctx).pop();
                  unawaited(Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReportUserScreen(targetDefault: directPartner),
                    ),
                  ));
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.poll),
              title: const Text('發起投票'), // 批次 D；文案草案
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PollCreateScreen(room: widget.room),
                  ),
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: const Text('成員管理'), // 2.2
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GroupMemberManageScreen(
                      loadMembers: () async {
                        final participants = widget.room.getParticipants();
                        return [
                          for (final p in participants) p.id,
                        ];
                      },
                      inviteMember: (mxid) => widget.room.invite(mxid),
                      kickMember: (mxid) => widget.room.kick(mxid),
                    ),
                  ),
                ));
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openSearch() {
    unawaited(Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MessageSearchScreen(client: widget.room.client)),
    ));
  }

  // ── 表情面板 ──────────────────────────────────────────────────────────

  void _toggleEmojiPanel() {
    setState(() => _emojiOpen = !_emojiOpen);
    if (_emojiOpen) {
      // 開啟面板時收起鍵盤（免得兩者擠在一起）。
      FocusScope.of(context).unfocus();
    }
  }

  void _insertEmoji(String emoji) {
    final selection = _inputController.selection;
    final text = _inputController.text;
    final offset = selection.baseOffset < 0 ? text.length : selection.baseOffset;
    final newText = text.replaceRange(offset, selection.extentOffset < 0 ? offset : selection.extentOffset, emoji);
    _inputController
      ..text = newText
      ..selection = TextSelection.collapsed(offset: offset + emoji.length);
  }

  /// P2.15 提案：撥出一對一通話（SDK 官方 `inviteToCall`，userId 帶
  /// directChatMatrixID 以避免自己的其他裝置誤響），成功後進全螢幕通話畫面。
  /// 失敗（不支援／已有通話進行中／非一對一）以 SnackBar 告知，不 crashes。
  Future<void> _startCall({required bool video}) async {
    final manager = widget.callManager;
    if (manager == null || _calling) {
      return;
    }
    // 批次 II-e：若已有進行中的通話（使用者按返回離開畫面後），點通話按鈕
    // 應回到通話狀態，而非重撥或無反應。
    final active = manager.activeCall;
    if (active != null && !active.callHasEnded && active.room.id == widget.room.id) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => CallScreen(session: active, manager: manager),
          fullscreenDialog: true,
        ),
      );
      return;
    }
    // 若已有進行中的來電（同房間），直接加入而非重新撥打。
    final incoming = manager.incomingCall.value;
    if (incoming != null && !incoming.callHasEnded && incoming.room.id == widget.room.id) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => CallScreen(session: incoming, manager: manager),
          fullscreenDialog: true,
        ),
      );
      return;
    }
    setState(() => _calling = true);
    try {
      final session = await manager.startCall(widget.room, video: video);
      if (!mounted) {
        await session.hangup(reason: CallErrorCode.userHangup);
        return;
      }
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => CallScreen(session: session, manager: manager),
          fullscreenDialog: true,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法撥打：$e')), // 文案草案，待人類定稿
        );
      }
    } finally {
      if (mounted) {
        setState(() => _calling = false);
      }
    }
  }

  /// P2.15 提案：發起群組通話（mesh），成功後進全螢幕群組通話畫面。
  Future<void> _startGroupCall() async {
    final manager = widget.callManager;
    if (manager == null || _calling) {
      return;
    }
    // 若已有進行中的群組通話（自己發起或遠端發起），直接加入而非重新發起。
    final existing = manager.activeGroupCall.value ?? manager.incomingGroupCall.value;
    if (existing != null && existing.room.id == widget.room.id) {
      if (mounted) {
        await Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => GroupCallScreen(groupCall: existing, manager: manager),
            fullscreenDialog: true,
          ),
        );
      }
      return;
    }
    setState(() => _calling = true);
    try {
      final gc = await manager.startGroupCall(widget.room);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('群組通話已發起（mesh）。Element X 使用者將看到「Custom event」，這是協定差異，非錯誤。'), // 草案文案
            duration: Duration(seconds: 4),
          ),
        );
      }
      if (!mounted) {
        await manager.leaveGroupCall();
        return;
      }
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupCallScreen(groupCall: gc, manager: manager),
          fullscreenDialog: true,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法發起群組通話：$e')), // 文案草案
        );
      }
    } finally {
      if (mounted) {
        setState(() => _calling = false);
      }
    }
  }


  @override
  Widget build(BuildContext context) {
    final me = widget.room.client.userID ?? '';
    final latestOwnIndex = _messages.lastIndexWhere((m) => m.sender == me);
    final rows = _buildRows(me, latestOwnIndex);
    Color? bg;
    if (_roomBackground != null) {
      final hex = _roomBackground!.replaceFirst('#', '');
      final val = int.tryParse(hex, radix: 16);
      if (val != null) bg = Color(val | 0xFF000000);
    }
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(
          widget.room.name.isNotEmpty ? widget.room.name : widget.room.id,
          overflow: TextOverflow.ellipsis,
        ), // 文案／視覺待 UI 定稿
        actions: [
          // P2.15＋批次 G（人類批准）：通話入口合併為**一鈕＋選單**
          // （音訊／視訊／mesh／LiveKit 全保留；條件不變：direct→_startCall、
          // 非 direct→mesh/LiveKit）。併入後條件 Retro = callManager != null。
          // 併入前：進行中以 disabled 表達（mesh）；合併後統一以 spinner 取代。
          if (widget.callManager != null)
            if (_calling)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              PopupMenuButton<String>(
                tooltip: '通話', // 文案草案，待人類設計定稿
                icon: const Icon(Icons.call_outlined),
                onSelected: (value) {
                  switch (value) {
                    case 'audio':
                      unawaited(_startCall(video: false));
                    case 'video':
                      unawaited(_startCall(video: true));
                    case 'mesh':
                      unawaited(_startGroupCall());
                    case 'livekit':
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LiveKitCallScreen(
                            room: widget.room,
                            manager: widget.callManager!,
                          ),
                        ),
                      );
                  }
                },
                itemBuilder: (ctx) => [
                  if (_callsAvailable) ...[
                    const PopupMenuItem(value: 'audio', child: Text('音訊通話')), // 文案草案
                    const PopupMenuItem(value: 'video', child: Text('視訊通話')), // 文案草案
                  ],
                  if (widget.callManager != null && !widget.room.isDirectChat) ...[
                    const PopupMenuItem(
                      value: 'mesh',
                      child: Text('群組通話（mesh）'),
                    ),
                    const PopupMenuItem(
                      value: 'livekit',
                      child: Text('LiveKit 群組通話（實驗）'),
                    ),
                  ],
                ],
              ),
          IconButton(
            tooltip: '搜尋',
            onPressed: _openSearch,
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: '更多',
            onPressed: _openRoomMenu,
            icon: const Icon(Icons.menu),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Text(_message ?? '還沒有訊息'),
                      )
                    : ListView(
                        controller: _scrollController,
                        children: [
                          // 批次 D：載入更早訊息（手動按鈕，非自動無限滾動）。
                          // 本批發現按鈕先前未接線（analyzer unused_element
                          // _historyButtonVisible/_requestHistory）→ 補回。
                          if (_historyButtonVisible)
                            Center(
                              child: _historyLoading
                                  ? const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : TextButton(
                                      onPressed: () =>
                                          unawaited(_requestHistory()),
                                      child: const Text('載入更早訊息'), // 文案草案
                                    ),
                            ),
                          ...rows,
                        ],
                      ),
          ),
          if (_showScrollDown && !_uploading && rows.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 4),
                child: IconButton.filledTonal(
                  tooltip: '滑到底部',
                  onPressed: () {
                    if (_scrollController.hasClients) {
                      _scrollController.animateTo(
                        _scrollController.position.maxScrollExtent,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      );
                    }
                  },
                  icon: const Icon(Icons.arrow_downward),
                ),
              ),
            ),
          if (_uploading) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('上傳中 $_uploadIndex/$_uploadTotal · $_uploadStage'),
                  Text('檔名：$_uploadName（已用 ${_formatUploadElapsed()}）'),
                ],
              ),
            ),
          ],
          // 批次 E：回覆狀態 → 預覽列（輸入列上方）。
          if (_replyTo != null) _buildReplyBar(_replyTo!),
          _buildInputRow(),
          if (_emojiOpen)
            Container(
              color: Theme.of(context).colorScheme.surface,
              height: 300,
              child: EmojiPanel(onEmojiSelected: _insertEmoji),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildRows(String me, int latestOwnIndex) {
    final rows = <Widget>[];
    String? previousDayLabel;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      final day = m.sentAt == null ? null : daySeparatorLabel(m.sentAt!);
      if (day != null && day != previousDayLabel) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Align(
              child: Text(
                day,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
        );
        previousDayLabel = day;
      }
      final own = m.sender == me;
      final showRead = own && i == latestOwnIndex && _isReadByOthers(m);
      rows.add(_messageRow(m, own: own, showRead: showRead));
    }
    return rows;
  }

  Widget _messageRow(ChatMessageView m, {required bool own, required bool showRead}) {
    final time = m.sentAt == null ? '' : formatChatTime(m.sentAt!);
    final bubbleColor = own
        ? Theme.of(context).colorScheme.primaryContainer
        : Theme.of(context).colorScheme.surfaceContainerHighest;
    // 批次 E：長按 → 動作選單；左右滑動（速度門檻 500px/s，草案）→ 回覆。
    // 未註冊 onTap → 圖片 tile 既有點擊開預覽不受影響。
    final content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => unawaited(_showMessageActions(m, own)),
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v.abs() >= 500) {
          _openReply(m);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: m.isPoll && m.event != null
            ? _ChatPollTile(message: m, timeline: _timeline)
            : m.isImage
                ? _ChatImageTile(
                    message: m,
                    loadImage: _loadImage,
                    onOpenImage: _openImagePreview,
                  )
                : Text(m.body),
      ),
    );
    final reactions = _reactionsOf(m);

    if (own) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showRead)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '已讀', // 文案待定稿；資料來源：SDK 官方 receipts（僅顯示既有資料）
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (time.isNotEmpty)
                  Text(time, style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(width: 6),
                Flexible(child: content),
              ],
            ),
            if (reactions.isNotEmpty) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.topRight,
                child: _reactionChips(m, reactions),
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 批次 E：發送者頭像（官方 avatar mxc；無頭像 → 首字圓圈）。
          _SenderAvatar(
            label: m.sender,
            avatarUri: _senderAvatarUri(m),
            client: widget.room.client,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.sender, style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: content),
                    if (time.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(time, style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ],
                ),
                if (reactions.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.topLeft,
                    child: _reactionChips(m, reactions),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 批次 E：發送者頭像 Uri。官方資料來源：房間 `m.room.member` state 的
  /// `avatar_url`（SDK `Room.getState`，**純記憶體讀取、無副作用**）。
  /// 不用 `Event.senderFromMemoryOrFallback`：它會 fire-and-forget
  /// `requestUser`（觸碰 DB；注入測試環境未開啟 → 非同步錯誤）。
  /// 無 state／無例外 → null → 頭像磚退回首字圓圈。
  Uri? _senderAvatarUri(ChatMessageView m) {
    final event = m.event;
    if (event == null) {
      return null;
    }
    try {
      final member = widget.room.getState(EventTypes.RoomMember, event.senderId);
      final url = member?.content['avatar_url'];
      if (url is String && url.isNotEmpty) {
        return Uri.tryParse(url);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 批次 E：這則訊息的表情反應聚合（官方 m.annotation；SDK Timeline
  /// `aggregatedEvents[eventId][RelationshipTypes.reaction]`）→ 每個 emoji 數量。
  Map<String, int> _reactionsOf(ChatMessageView m) {
    final timeline = _timeline;
    final eventId = m.event?.eventId;
    if (timeline == null || eventId == null) {
      return const {};
    }
    try {
      final set = timeline.aggregatedEvents[eventId]?[RelationshipTypes.reaction];
      if (set == null) {
        return const {};
      }
      final out = <String, int>{};
      for (final e in set) {
        final key = (e.content['m.relates_to'] as Map<String, dynamic>?)?['key'];
        if (key is String && key.isNotEmpty) {
          out.update(key, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// 批次 E：送出表情反應（SDK 官方 `Room.sendReaction`）。重複送同一表情
  /// 由 server 拒絕（官方 MSC2677 防重）→ SnackBar。
  Future<void> _addReaction(ChatMessageView m, String emoji) async {
    final event = m.event;
    if (event == null) {
      return;
    }
    try {
      await widget.room.sendReaction(event.eventId, emoji);
      if (mounted) {
        setState(() {}); // 觸發重繪（chips 由 timeline 聚合在新幀取數）。
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('反應失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 批次 E：進入回覆狀態（滑動訊息／長按選單回覆）。
  void _openReply(ChatMessageView m) {
    setState(() => _replyTo = m);
  }

  /// 批次 E：表情反應 chips（草案 UI；點擊 → 送同 emoji 反應）。
  Widget _reactionChips(ChatMessageView m, Map<String, int> reactions) {
    return Wrap(
      spacing: 6,
      children: [
        for (final entry in reactions.entries)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => unawaited(_addReaction(m, entry.key)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(entry.key),
                  const SizedBox(width: 4),
                  Text(
                    '${entry.value}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// 批次 E：長按訊息 → 動作選單（草案；全 UI 文案待人類設計定稿）。
  /// 表情反應（預設 6 emoji 列）／回覆／複製文字／檢舉／分享至外部。
  /// 條件：無 event（注入測試環境）→ 無反應列；圖片／投票 → 無複製與分享
  /// （圖片分享在預覽畫面已有；投票 body 為協定 fallback 文字、無意義）；
  /// 本人訊息 → 無檢舉。
  Future<void> _showMessageActions(ChatMessageView m, bool own) async {
    final hasEvent = m.event != null;
    final preview = m.body.isEmpty
        ? '(無文字)'
        : (m.isPoll ? '[投票]' : m.body);
    // 動作先由 sheet 回傳代號，回到 State context（sheet 已關）再執行，
    // 避免 pop 後仍觸碰 builder context。
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  '${m.sender}：$preview',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (hasEvent) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      // 預設 emoji 組為草案，待人類設計定稿。
                      for (final emoji in const ['👍', '❤️', '😂', '😮', '😢', '🙏'])
                        TextButton(
                          onPressed: () => Navigator.of(context).pop('react:$emoji'),
                          child: Text(emoji),
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
            ],
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('回覆'), // 文案草案
              onTap: () => Navigator.of(context).pop('reply'),
            ),
            if (!m.isImage && !m.isPoll)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('複製文字'), // 文案草案
                onTap: () => Navigator.of(context).pop('copy'),
              ),
            if (!own)
              ListTile(
                leading: const Icon(Icons.report_outlined),
                title: const Text('檢舉'), // 文案草案
                onTap: () => Navigator.of(context).pop('report'),
              ),
            if (!m.isImage && !m.isPoll)
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('分享至外部'), // 文案草案
                onTap: () => Navigator.of(context).pop('share'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    if (action.startsWith('react:')) {
      unawaited(_addReaction(m, action.substring('react:'.length)));
      return;
    }
    switch (action) {
      case 'reply':
        setState(() => _replyTo = m);
      case 'copy':
        unawaited(Clipboard.setData(ClipboardData(text: m.body)));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已複製')), // 文案草案
        );
      case 'report':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ReportUserScreen(targetDefault: m.sender),
          ),
        );
      case 'share':
        await _shareMessageText(m.body);
    }
  }

  /// 批次 E：把訊息文字經系統分享 sheet 分享到外部 App（share_plus，
  /// 人類 2026-11-01 批准的分享路徑）。
  Future<void> _shareMessageText(String text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('分享失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 批次 E：回覆預覽列（輸入列上方；點 X 解除回覆狀態）。草案 UI。
  Widget _buildReplyBar(ChatMessageView reply) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          const Icon(Icons.reply, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${reply.sender}：${reply.isPoll ? '[投票]' : reply.body}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          IconButton(
            tooltip: '解除回覆', // 文案草案
            onPressed: () => setState(() => _replyTo = null),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  /// 「已讀」顯示：官方 receipts 中是否有**他人**已讀本則事件
  /// （SDK `Event.receipts`；App 端不自行實作 receipt 協定）。
  bool _isReadByOthers(ChatMessageView m) {
    final event = m.event;
    if (event == null) {
      return false;
    }
    try {
      final me = widget.room.client.userID;
      return event.receipts.any((r) => r.user.id != me);
    } catch (_) {
      return false;
    }
  }

  Widget _buildInputRow() {
    final hasText = _inputController.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Row(
        children: [
          // 批次 G（人類批准）：輸入列附件三鈕合一為單一「＋」→
          // _showAttachPicker 三項選單（相機／照片／影片／檔案）。
          IconButton(
            tooltip: '新增附件', // 文案草案
            onPressed: _uploading ? null : _showAttachPicker,
            icon: const Icon(Icons.add_circle_outline),
          ),

          Expanded(
            child: TextField(
              controller: _inputController,
              enabled: !_sending,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => unawaited(_onSend()),
              decoration: InputDecoration(
                hintText: '輸入訊息…', // 文案待定稿
                isDense: true,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(24)),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  tooltip: _emojiOpen ? '收起表情面板' : '表情',
                  onPressed: _toggleEmojiPanel,
                  icon: Icon(
                    Icons.emoji_emotions_outlined,
                    color: _emojiOpen
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              ),
            ),
          ),
          // 右下角：有文字 → 送出；無文字 → mic（disabled）。
          // 語音訊息功能不在藍圖（人類決定 disabled，僅佔位）。
          if (hasText)
            IconButton(
              tooltip: '送出',
              onPressed: _sending ? null : () => unawaited(_onSend()),
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            )
          else
            IconButton(
              tooltip: '語音訊息（尚未提供）',
              onPressed: null,
              icon: const Icon(Icons.mic_none),
            ),
        ],
      ),
    );
  }
}

/// 訊息頭像圓（草案）。
/// 批次 E：訊息發送者頭像（官方 avatar mxc → `Uri.getDownloadUri` →
/// NetworkImage；與 rooms_screen `_RoomAvatar` 同模式）。無頭像或
/// 注入測試（event 為 null → avatarUri 為 null）→ 首字圓圈 fallback，
/// 與原本 `_InitialAvatar` 顯示一致。草案 UI（頭像尺寸／樣式待人類定稿）。
class _SenderAvatar extends StatelessWidget {
  const _SenderAvatar({required this.label, required this.client, this.avatarUri});

  final String label;
  final Client client;

  /// 已由呼叫端 try/catch 提取的頭像 Uri（可能為 null）。
  final Uri? avatarUri;

  @override
  Widget build(BuildContext context) {
    final text = label.runes.isEmpty
        ? '?'
        : String.fromCharCode(label.runes.first);
    if (avatarUri == null) {
      return CircleAvatar(child: Text(text));
    }
    return FutureBuilder<(Uri, bool)>(
      future: () async {
        final uri = await avatarUri!.getThumbnailUri(client, width: 64, height: 64);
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
        return CircleAvatar(child: Text(text));
      },
    );
  }
}

/// 圖片訊息磚（骨架，無樣式／不寫死寬度，版面待人類設計定稿）。
/// 批次 D：投票卡片（草案；待人類設計定稿）。
/// 採 SDK 官方 msc_3381_polls extension：`parsedPollEventContent`（問題/選項）、
/// `getPollResponses(timeline)`（票數）、`answerPoll`（投票）、`endPoll`（結束）。
/// 零加密邏輯（事件由房間加密機制處理）。
class _ChatPollTile extends StatefulWidget {
  const _ChatPollTile({required this.message, required this.timeline});

  final ChatMessageView message;
  final Timeline? timeline; // 注入 loader 的測試環境為 null（僅顯示內容）

  @override
  State<_ChatPollTile> createState() => _ChatPollTileState();
}

class _ChatPollTileState extends State<_ChatPollTile> {
  bool _voting = false;
  Map<String, Set<String>> _responses = {};
  bool _ended = false;

  Event? get _event => widget.message.event;
  bool get _interactive => _event != null && widget.timeline != null;

  @override
  void initState() {
    super.initState();
    _refreshResponses();
  }

  void _refreshResponses() {
    final event = _event;
    final timeline = widget.timeline;
    if (event == null || timeline == null) {
      return;
    }
    try {
      // 批次 E：dual 前綴相容（unstable SDK 官方＋stable；接收端也認
      // Element 系發出的穩定型別事件）。
      _responses = pollResponsesCompat(timeline, event.eventId);
      _ended = pollEndedCompat(timeline, event.eventId);
    } catch (_) {
      // timeline 尚未聚合（首次 sync）；保守顯示為未投。
    }
  }

  Future<void> _vote(String answerId) async {
    final event = _event;
    if (event == null || _voting || _ended) {
      return;
    }
    setState(() => _voting = true);
    try {
      await event.answerPoll([answerId]);
      if (mounted) {
        setState(() {
          _voting = false;
          _refreshResponses();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _voting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法投票：$e')), // 文案草案
        );
      }
    }
  }

  Future<void> _endPoll() async {
    final event = _event;
    if (event == null) {
      return;
    }
    try {
      // 批次 E：結束事件補 org.matrix.msc1767.text fallback 文字
      //（人類批准方向；Element X 端顯示「已結束」待實機複測 ⚠️待查證）。
      await endPollWithFallback(event.room, event);
      if (mounted) {
        setState(() {
          _refreshResponses();
          _ended = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法結束投票：$e')), // 文案草案
        );
      }
    }
  }

  /// 我票（開放投票的 responses 含我；匿名投票一律不顯示——草案）。
  bool _iVoted(String? userID) {
    return userID != null && _responses.containsKey(userID);
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    if (event == null) {
      return Text(widget.message.body); // 注入測試無 event：退回文字
    }
    // 批次 E：dual 前綴解析（SDK `parsedPollEventContent` 只認 unstable 鍵，
    // 且回側強制要求 msc1767 fallback 欄位；穩定型別事件會直接 throw）。
    final poll = pollStartContentCompat(event);
    if (poll == null) {
      return Text(widget.message.body);
    }
    final myId = event.room.client.userID;
    final question = poll.question.mText;
    final options = poll.answers;
    final isOwn = event.senderId == myId;
    final voted = _iVoted(myId);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '投票 ${_ended ? '（已結束）' : ''}', // 文案草案
          style: Theme.of(context).textTheme.labelSmall,
        ),
        Text(question, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        if (!_ended && _interactive && !voted && !isOwn)
          for (final option in options)
            TextButton(
              onPressed: _voting ? null : () => _vote(option.id),
              child: Text(option.mText),
            )
        else
          // 已投／已結束／非互動：顯示選項＋票數（若可聚合）。
          for (final option in options)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  voted && _isMyChoice(myId, option.id) ? '☑ ' : '☐ ',
                ),
                Text(option.mText),
                if (_responses.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${_countVotes(option.id)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ],
            ),
        if (isOwn && !_ended && _interactive)
          TextButton(
            onPressed: _endPoll,
            child: const Text('結束投票'), // 文案草案
          ),
        // 範圍限制（草案）：SDK 走 unstable `org.matrix.msc3381.*`，
        // Element 可能僅顯示 fallback 文字、看不到本投票卡片。
      ],
    );
  }

  bool _isMyChoice(String? userID, String answerId) {
    return userID != null && _responses[userID]?.contains(answerId) == true;
  }

  int _countVotes(String answerId) {
    var n = 0;
    _responses.forEach((_, votes) {
      if (votes.contains(answerId)) {
        n++;
      }
    });
    return n;
  }
}

/// 圖片位元組皆來自 SDK 官方 `downloadAndDecryptAttachment`（加密由 SDK 處理）；
/// 失敗時顯示文字占位，不出現自製解密／下載邏輯。
/// 批次 D：點擊進全屏預覽（ImagePreviewScreen，草案）。
class _ChatImageTile extends StatelessWidget {
  const _ChatImageTile({required this.message, required this.loadImage, required this.onOpenImage});

  final ChatMessageView message;
  final Future<MatrixFile?> Function(ChatMessageView) loadImage;
  final void Function(ChatMessageView, Uint8List? bytes) onOpenImage;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MatrixFile?>(
      future: loadImage(message),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Text('[圖片：載入中…]');
        }
        final file = snapshot.data;
        if (file == null) {
          return Text(
            message.body.isNotEmpty ? message.body : '[圖片：無法載入]',
          );
        }
        // 無固定寬高：由父層條件約束（螢幕寬）自然限制，
        // 超寬圖依 BoxFit.contain 縮放。
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onOpenImage(message, file.bytes),
          child: Image.memory(
            file.bytes,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.low,
          ),
        );
      },
    );
  }
}
