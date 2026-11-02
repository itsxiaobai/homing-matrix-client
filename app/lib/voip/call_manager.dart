// P2.15 提案（人類指示 2026-11-01）— 一對一通話管理（草案）。
// 組接：SDK 官方 VoIP（`m.call.*`）＋ RingWebRTCDelegate（flutter_webrtc）。
// 邊界：本檔不寫加密／金鑰程式碼（E2EE keyProvider 不啟用，SDK 預設行為）；
// 群組通話暫緩；來電偵測僅在 App 接近活躍時運作（背景推送不在本批）。
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

import 'ring_delegate.dart';

/// 通話狀態的顯示文案映射（草案，待人類定稿；供 UI 與測試共用純函式）。
String callStateLabel(CallState s) {
  switch (s) {
    case CallState.kFledgling:
      return '準備中';
    case CallState.kWaitLocalMedia:
      return '取得麥克風／攝影機…';
    case CallState.kCreateOffer:
      return '建立邀請…';
    case CallState.kInviteSent:
      return '撥打中…';
    case CallState.kCreateAnswer:
      return '建立接聽…';
    case CallState.kRinging:
      return '響鈴中…';
    case CallState.kConnecting:
      return '連線中…';
    case CallState.kConnected:
      return '通話中';
    case CallState.kEnding:
      return '掛斷中…';
    case CallState.kEnded:
      return '已結束';
  }
}

/// 通話計時顯示（純函式）：mm:ss（>=1h 使用 h:mm:ss）。
String formatCallDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  final sm = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sm' : '${m.toString().padLeft(2, '0')}:$sm';
}

class CallManager extends ChangeNotifier {
  CallManager({required this.client});

  final Client client;

  RingWebRTCDelegate? _delegate;
  VoIP? _voip;
  bool _initialized = false;

  /// SDK 回呼層（供未來鈴聲／未接來電 UI 接口查驗用；目前未接來電僅記於
  /// `onMissedCall` 流，App 尚未顯示未接清單）。
  RingWebRTCDelegate? get delegate => _delegate;

  @override
  void dispose() {
    _delegate?.dispose();
    super.dispose();
  }

  /// 初始化失敗訊息（如裝置不支援／初始化例外）；非 null 時通話入口應禁用告知。
  String? callSupportError;

  /// 目前唯一在意的通話（一對一框架：同時僅一通）。
  CallSession? activeCall;

  /// 來電會話（非 null 時 UI 應顯示來電按鈕／彈出通話畫面）。
  final ValueNotifier<CallSession?> incomingCall = ValueNotifier(null);

  /// 群組通話（mesh）進行中。
  final ValueNotifier<GroupCallSession?> activeGroupCall = ValueNotifier(null);

  /// 來電／遠端發起的群組通話（需使用者加入）。
  final ValueNotifier<GroupCallSession?> incomingGroupCall = ValueNotifier(null);

  void ensureInit() {
    if (_initialized) {
      return;
    }
    try {
      final delegate = RingWebRTCDelegate();
      final voip = VoIP(client, delegate);
      _delegate = delegate;
      _voip = voip;
      _initialized = true;

      delegate.onNewCall.listen(_onNewCall);
      delegate.onCallEnded.listen(_onCallEnded);
      delegate.onNewGroupCall.listen(_onNewGroupCall);
      delegate.onGroupCallEnded.listen(_onGroupCallEnded);
    } catch (e) {
      callSupportError = '通話功能初始化失敗：$e';
      _initialized = true; // 不重試；UI 以 callSupportError 告知。
    }
    notifyListeners();
  }

  bool get isSupported => _initialized && callSupportError == null;

  void _onNewCall(CallSession session) {
    // 一對一僅在意來電（kIncoming）；去電由 startCall 自行接管。
    if (session.direction != CallDirection.kIncoming) {
      return;
    }
    // 正忙碌中（已有另一通進行中）→ SDK 另有 missed 流程，此處僅表現最新一通。
    if (activeCall != null && !(activeCall?.callHasEnded ?? true)) {
      return;
    }
    activeCall = session;
    incomingCall.value = session;
    notifyListeners();
  }

  void _onCallEnded(CallSession session) {
    if (identical(activeCall, session)) {
      activeCall = null;
      if (identical(incomingCall.value, session)) {
        incomingCall.value = null;
      }
      notifyListeners();
    } else if (identical(incomingCall.value, session)) {
      incomingCall.value = null;
      notifyListeners();
    }
  }

  /// 批次 II-c：通話結束時由 UI 主動清除 SDK 狀態（SDK 的 onCallEnded 有時不觸發，
  /// 導致「前一次通話的身份還留在通話中」）。僅在 identical 時清除，避免誤清。
  void clearCall(CallSession session) {
    var changed = false;
    if (identical(activeCall, session)) {
      activeCall = null;
      changed = true;
    }
    if (identical(incomingCall.value, session)) {
      incomingCall.value = null;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  void clearGroupCall(GroupCallSession gc) {
    var changed = false;
    if (identical(activeGroupCall.value, gc)) {
      activeGroupCall.value = null;
      changed = true;
    }
    if (identical(incomingGroupCall.value, gc)) {
      incomingGroupCall.value = null;
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  void _onNewGroupCall(GroupCallSession gc) {
    // 自己發起的（enter 後 handleNewGroupCall 仍會觸發）→ 只在尚未設定時更新。
    if (activeGroupCall.value == null) {
      activeGroupCall.value = gc;
    }
    // 遠端發起 → 記為 incoming（除非自己剛 enter）。
    if (gc.state != GroupCallState.entered && incomingGroupCall.value == null) {
      incomingGroupCall.value = gc;
    }
    notifyListeners();
  }

  void _onGroupCallEnded(GroupCallSession gc) {
    if (identical(activeGroupCall.value, gc)) {
      activeGroupCall.value = null;
    }
    if (identical(incomingGroupCall.value, gc)) {
      incomingGroupCall.value = null;
    }
    notifyListeners();
  }

  void clearIncoming() {
    if (incomingCall.value != null) {
      incomingCall.value = null;
      notifyListeners();
    }
  }

  /// 撥打：一對一（direct chat）的純音訊或含視訊；userId 帶
  /// `room.directChatMatrixID`（SDK 建議：避免自己的其他裝置誤響）。
  Future<CallSession> startCall(Room room, {bool video = false}) async {
    ensureInit();
    if (!isSupported) {
      throw StateError(callSupportError ?? '通話功能不可用');
    }
    final current = activeCall;
    if (current != null && !current.callHasEnded) {
      throw StateError('已有通話進行中');
    }
    if (!room.isDirectChat) {
      throw StateError('本批次僅支援一對一通話');
    }
    final session = await _voip!.inviteToCall(
      room,
      video ? CallType.kVideo : CallType.kVoice,
      userId: room.directChatMatrixID,
    );
    activeCall = session;
    notifyListeners();
    return session;
  }

  /// 發起群組通話（mesh）：建立 GroupCallSession 並 enter()。
  /// 回傳後 UI 應顯示 GroupCallScreen；遠端發起由 SDK handleNewGroupCall 觸發。
  Future<GroupCallSession> startGroupCall(Room room) async {
    ensureInit();
    if (!isSupported) {
      throw StateError(callSupportError ?? '通話功能不可用');
    }
    if (activeGroupCall.value != null) {
      throw StateError('已有群組通話進行中');
    }
    final backend = MeshBackend();
    final gc = await _voip!.fetchOrCreateGroupCall(
      room.id,
      room,
      backend,
      'm.call',
      'm.room',
    );
    await gc.enter();
    activeGroupCall.value = gc;
    notifyListeners();
    return gc;
  }

  Future<void> leaveGroupCall() async {
    final gc = activeGroupCall.value;
    if (gc == null) {
      return;
    }
    try {
      await gc.leave();
    } catch (e) {
      // 已離開或例外：記錄但不清除錯誤；仍清狀態避免 UI 卡住。
      // ignore: avoid_print
      print('leaveGroupCall failed: $e');
    }
    activeGroupCall.value = null;
    incomingGroupCall.value = null;
    notifyListeners();
  }

  Future<void> answerCurrent() async {
    final session = incomingCall.value ?? activeCall;
    if (session == null) {
      return;
    }
    await session.answer();
    notifyListeners();
  }

  Future<void> rejectCurrent() async {
    final session = incomingCall.value;
    if (session == null) {
      return;
    }
    await session.reject();
    incomingCall.value = null;
    notifyListeners();
  }

  Future<void> hangupCurrent() async {
    final session = activeCall;
    if (session == null || session.callHasEnded) {
      return;
    }
    await session.hangup(reason: CallErrorCode.userHangup);
  }
}
