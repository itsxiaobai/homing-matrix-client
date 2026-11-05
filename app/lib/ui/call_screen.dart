// P2.15 提案（人類指示 2026-11-01）— 一對一通話畫面（草案，待人類設計定稿）。
// UI 骨架：來電（接聽／掛斷）→ 通話中（遠端大畫面＋本機小畫面、控鈕：靜音／攝影機／掛斷）。
// 電話緞帶與樣式全由人類定稿；本檔不引入任何音檔／logo（AGENTS.md）。
// 通話行為全部呼叫 SDK 官方 `CallSession` 方法；不寫任何加密／金鑰程式碼。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:pip/pip.dart' show PipState;
import 'package:matrix/matrix.dart';

import '../pip_helper.dart';
import '../call_log.dart';
import '../voip/call_manager.dart';

/// 全螢幕通話畫面。`session` 由 CallManager 建立後注入。
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.session, required this.manager});

  final CallSession session;
  final CallManager manager;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with WidgetsBindingObserver {
  CallSession get session => widget.session;

  RTCVideoRenderer? _remoteRenderer;
  // SDK 內部型別 WrappedMediaStream 未被 package:matrix 匯出（不可命名），
  // 僅保存參照以判斷「同一 stream 不重綁」。屬 SDK 官方物件之參考。
  Object? _remoteStreamRef;
  RTCVideoRenderer? _localRenderer;
  Object? _localStreamRef;
  CallState _state = CallState.kFledgling;
  bool _micMuted = false;
  // Suggestion #6「支援通話放音裝置調整（參考 Discord）」：揚聲器開關草案——
  // 預設送話器（earpiece）＝Webrtc 官方預設；切換走 flutter_webrtc 官方
  // `Helper.setSpeakerphoneOn`（media_stream_track_impl.dart L83 官方取代
  // 已棄用的 enableSpeakerphone）。
  bool _speakerOn = false;
  DateTime? _callStartedAt;
  bool _connected = false;
  bool _rejected = false;
  bool _callLogged = false;
  bool _videoMuted = false;
  bool _controlsVisible = true; // 批次 II⑦：控制列可收合（人類拍板「只收合控制列」）。
  bool _togglingMic = false; // 批次 II⑥：避免重複點擊 race。
  bool _togglingCam = false;
  bool _wasInPip = false;
  bool _pipActive = false;
  StreamSubscription<CallState>? _stateSub;
  StreamSubscription<MediaStream>? _localStreamChangedSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 批次 II-h：PiP 狀態回呼。
    unawaited(PipHelper.registerObserver((state) {
      if (!mounted) return;
      if (state == PipState.pipStateStarted) {
        setState(() {
          _wasInPip = true;
          _pipActive = true; // 批次 II-j：統一與 group 相同（原為 false）。
          _controlsVisible = false;
        });
      } else if (state == PipState.pipStateStopped) {
        setState(() {
          _wasInPip = false;
          _pipActive = false;
          _controlsVisible = true;
        });
      }
    }));
    _state = session.state;
    _callStartedAt = DateTime.now();
    _micMuted = session.isMicrophoneMuted;
    _videoMuted = session.isLocalVideoMuted;
    _stateSub = session.onCallStateChanged.stream.listen((s) {
      if (!mounted) {
        return;
      }
      setState(() {
        _state = s;
        // 批次 II⑥：狀態變化時同步 SDK 真值，避免本地旗標與實際 track 脫鉤。
        _micMuted = session.isMicrophoneMuted;
        _videoMuted = session.isLocalVideoMuted;
        if (s == CallState.kConnected) _connected = true;
      });
      if (s == CallState.kConnected || s == CallState.kConnecting) {
        unawaited(_attachStreams());
        // 批次 II-h：通話接通後啟動前景服務，避免最小化被回收。
        unawaited(_startCallForegroundService());
      }
      if (s == CallState.kEnded) {
        unawaited(_stopCallForegroundService());

        // 批次 II-c：清除 SDK 狀態（避免「前一次通話的身份還留在通話中」）。
        unawaited(Future<void>.microtask(() {
          try {
            widget.manager.clearCall(session);
          } catch (_) {}
        }));
        // 批次 II-d：寫入通話紀錄（草案）。
        unawaited(_logCall(_rejected
            ? 'rejected'
            : (_connected ? 'completed' : 'missed')));
        // 保留一瞬間讓人看到「已結束」，然後可靠地關閉路由。
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (!mounted) return;
          final nav = Navigator.of(context, rootNavigator: true);
          if (nav.canPop()) {
            nav.pop();
          }
        });
      }
    });
    unawaited(_attachStreams());
    // 批次 II-f/j：相機關閉後重新開啟時 SDK 會 onStreamChanged（新增視訊 track），
    // 需重新綁定渲染器，否則畫面卡在轉圈/舊串流。註冊改為 helper（II-j）：
    // 若進入畫面當下尚無 local stream（如來電未接聽），_attachStreams 時補註冊。
    _registerLocalStreamListener();
  }

  // 批次 II-j：local stream 可能晚於 initState 產生（來電接聽流程），
  // 因此在 _attachStreams 也嘗試補註冊（每個 State 只註冊一次）。
  void _registerLocalStreamListener() {
    final local = session.localUserMediaStream;
    if (local == null || _localStreamChangedSub != null) return;
    _localStreamChangedSub = local.onStreamChanged.stream.listen((stream) {
      if (!mounted) return;
      unawaited(_rebindLocalRenderer(stream, local));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_wasInPip && !_pipActive) {
      // 批次 II-h：最小化時自動進入 PiP。
      unawaited(_autoEnterPip());
    }
    if (state == AppLifecycleState.resumed && _pipActive) {
      // 批次 II-j：與 group 相同——從 PiP 擴大回全螢幕時恢復控制列
      //（若 PiP 觀察者未及時觸發，此處為兜底）。
      if (mounted) setState(() { _pipActive = false; _controlsVisible = true; });
    }
  }

  Future<void> _autoEnterPip() async {
    final ok = await PipHelper.enter();
    if (ok && mounted) {
      setState(() {
        _wasInPip = true;
        _pipActive = true;
        _controlsVisible = false;
      });
    }
  }

  Future<void> _startCallForegroundService() async {
    try {
      await const MethodChannel('ring/call_service').invokeMethod('start');
    } catch (_) {}
  }

  Future<void> _stopCallForegroundService() async {
    try {
      await const MethodChannel('ring/call_service').invokeMethod('stop');
    } catch (_) {}
  }

  Future<void> _logCall(String outcome) async {
    if (_callLogged) return;
    _callLogged = true;
    final started = _callStartedAt ?? DateTime.now();
    final duration = DateTime.now().difference(started).inMilliseconds;
    final direction =
        session.direction == CallDirection.kIncoming ? 'incoming' : 'outgoing';
    final peerId = session.remoteUserId ?? session.room.id;
    final peerName = session.room.name.isNotEmpty ? session.room.name : peerId;
    await CallLog.add(
      direction: direction,
      peerId: peerId,
      peerName: peerName,
      roomId: session.room.id,
      isGroup: false,
      startedAt: started,
      durationMs: duration < 0 ? 0 : duration,
      outcome: outcome,
    );
  }

  Future<void> _rebindLocalRenderer(MediaStream stream, WrappedMediaStream local) async {
    await _localRenderer?.dispose();
    final renderer = RTCVideoRenderer();
    try {
      await renderer.initialize();
    } catch (_) {
      await renderer.dispose();
      return;
    }
    renderer.srcObject = stream;
    if (!mounted) {
      await renderer.dispose();
      return;
    }
    setState(() {
      _localStreamRef = local;
      _localRenderer = renderer;
    });
  }

  @override
  void dispose() {
    // 批次 II-e：使用者按返回離開畫面時**不**掛斷（通話繼續、退到聊天室），
    // 因此 dispose 不清除 SDK 狀態；僅在 kEnded／_hangup 時清除。
    // 批次 II-j：
    //   1) 補 removeObserver（原 II-h 替換靜默未命中 → 死亡 State 會在別的
    //      畫面最小化時觸發 auto-PiP）＋ unregisterObserver。
    //   2) 不再於 dispose 寫通話紀錄（原寫法會在「返回後通話繼續」時
    //      誤寫一筆 completed/failed；改僅於 kEnded／_hangup 寫入）。
    WidgetsBinding.instance.removeObserver(this);
    unawaited(PipHelper.unregisterObserver());

    _stateSub?.cancel();
    _localStreamChangedSub?.cancel();
    _remoteRenderer?.dispose();
    _localRenderer?.dispose();
    _remoteStreamRef = null;
    _localStreamRef = null;
    super.dispose();
  }

  /// 將 SDK 官方 WrappedMediaStream 綁到 flutter_webrtc 渲染器：
  /// 遠端大畫面（優先 usermedia）＋本機小畫面。不寫任何取流／加密邏輯。
  Future<void> _attachStreams() async {
    final remote = session.getRemoteStreams
        .where((s) => s.purpose == 'm.usermedia' && s.stream != null)
        .toList();
    final local = session.localUserMediaStream;
    // 批次 II-j：local stream 晚到時補註冊 onStreamChanged（避免重開轉圈問題復發）。
    _registerLocalStreamListener();

    if (remote.isNotEmpty) {
      final stream = remote.first;
      if (!identical(_remoteStreamRef, stream) || _remoteRenderer == null) {
        await _remoteRenderer?.dispose();
        final renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = stream.stream;
        if (mounted) {
          setState(() {
            _remoteStreamRef = stream;
            _remoteRenderer = renderer;
          });
        } else {
          await renderer.dispose();
        }
      }
    }
    if (local != null && local.stream != null) {
      if (!identical(_localStreamRef, local) || _localRenderer == null) {
        await _localRenderer?.dispose();
        final renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = local.stream;
        // 鏡像交給 RTCVideoView（mirror 屬 View 參數；renderer 層不用設定）。
        if (mounted) {
          setState(() {
            _localStreamRef = local;
            _localRenderer = renderer;
          });
        } else {
          await renderer.dispose();
        }
      }
    }
  }

  bool get _isVideoCall =>
      session.getLocalStreams.any((s) => s.purpose == 'm.usermedia') ||
      session.localUserMediaStream != null;

  Future<void> _toggleMic() async {
    if (_togglingMic || _state == CallState.kEnded) return;
    _togglingMic = true;
    final target = !_micMuted;
    // 批次 II-c：UI 先行反應（避免「嚴重延遲」），失敗回滾。
    if (mounted) setState(() => _micMuted = target);
    try {
      await session.setMicrophoneMuted(target);
      // 批次 II⑥：SDK 的 setMicrophoneMuted 僅設旗標，實際 track.enabled
      // 不一定翻轉 → 補上直接停用/啟用麥克風 track（WebRTC 標準做法）。
      final stream = session.localUserMediaStream?.stream;
      if (stream != null) {
        for (final t in stream.getAudioTracks()) {
          t.enabled = !target;
        }
      }
      if (mounted) {
        setState(() => _micMuted = session.isMicrophoneMuted);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _micMuted = session.isMicrophoneMuted);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('切換麥克風失敗：$e')),
        );
      }
    } finally {
      _togglingMic = false;
    }
  }

  Future<void> _toggleCamera() async {
    if (_togglingCam || _state == CallState.kEnded) return;
    _togglingCam = true;
    final target = !_videoMuted;
    // 批次 II-c：UI 先行反應。
    if (mounted) setState(() => _videoMuted = target);
    try {
      await session.setLocalVideoMuted(target);
      // 批次 II⑥：同上，直接翻轉攝影機 track.enabled。
      final stream = session.localUserMediaStream?.stream;
      if (stream != null) {
        for (final t in stream.getVideoTracks()) {
          t.enabled = !target;
        }
      }
      if (mounted) {
        setState(() => _videoMuted = session.isLocalVideoMuted);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _videoMuted = session.isLocalVideoMuted);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('切換攝影機失敗：$e')),
        );
      }
    } finally {
      _togglingCam = false;
    }
  }

  /// 批次 III-b（人類回報「通話時無法切換鏡頭」）：
  /// flutter_webrtc 官方 `Helper.switchCamera` 前後鏡頭切換（本地 track）。
  Future<void> _switchCamera() async {
    try {
      final local = session.localUserMediaStream?.stream;
      for (final t in local?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
        await Helper.switchCamera(t);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法切換鏡頭：$e')), // 文案草案
        );
      }
    }
  }

  Future<void> _hangup() async {
    try {
      await session.hangup(reason: CallErrorCode.userHangup);
      unawaited(_logCall(_connected ? 'completed' : 'failed'));
      widget.manager.clearCall(session);
      unawaited(_stopCallForegroundService());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('掛斷失敗：$e')),
        );
      }
    }
  }

  Future<void> _enterPip() async {
    final ok = await PipHelper.enter();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('此裝置不支援 PiP')), // 文案草案
      );
    }
  }

  Future<void> _answer() async {
    await session.answer();
    // Suggestion #6：接聽後套用揚聲器偏好（官方 Helper；失敗不影響通話）。
    try {
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (_) {}
  }

  /// 批次十一次：「支援通話放音裝置調整」改 **Discord 式輸出選單**（人類
  /// 指示「請依照 Discord 設計修改」＋參考圖 dc/1793614407662.jpg：底部
  /// sheet「選擇音訊輸出」＋分組「這個電話」＝電話（聽筒）／喇叭，radio
  /// 顯示當前選擇）。骨架為最小樣式（主題色；文案草案，待人類定稿）；
  /// 切換走同一官方 `Helper.setSpeakerphoneOn`。DC 分組內另列藍牙／耳機
  /// ——官方 Helper 無裝置清單來源，現階段僅兩項（披露）。
  Future<void> _showAudioOutputSheet() async {
    final deviceNote = '本機'; // 文案草案（無 device_info 依賴，不報型號）
    final result = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            // DC 範本格式：頂部把手。
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            Text('選擇音訊輸出', style: Theme.of(sheetContext).textTheme.titleMedium), // 文案草案
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '這個電話', // 文案草案（DC 分組名）
                  style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
            _audioOutputRow(
              sheetContext,
              title: '電話', // 文案草案
              subtitle: deviceNote,
              icon: Icons.smartphone,
              selected: !_speakerOn,
              onTap: () => Navigator.pop(sheetContext, false),
            ),
            _audioOutputRow(
              sheetContext,
              title: '喇叭', // 文案草案
              subtitle: deviceNote,
              icon: Icons.volume_up,
              selected: _speakerOn,
              onTap: () => Navigator.pop(sheetContext, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    // 依 sheet 選擇套用（官方 Helper；null＝關閉未選，不套用）。
    if (result != null) {
      await _setSpeaker(result);
    }
  }

  /// 批次十一次：sheet 內一列（骨架；radio 顯示當前選擇）。
  Widget _audioOutputRow(
    BuildContext sheetContext, {
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
              color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
            ),
      ),
      trailing: selected
          ? Icon(
              Icons.circle,
              size: 20,
              color: Theme.of(sheetContext).colorScheme.primary,
            )
          : Icon(
              Icons.circle_outlined,
              size: 20,
              color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
            ),
      onTap: onTap,
    );
  }

  /// 批次十一次：依 sheet 選擇套用放音裝置（官方 Helper；失敗回退 UI）。
  Future<void> _setSpeaker(bool target) async {
    setState(() => _speakerOn = target); // UI 先行反應。
    try {
      await Helper.setSpeakerphoneOn(target);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('切換放音裝置失敗：$e')), // 文案草案
        );
        setState(() => _speakerOn = !target);
      }
    }
  }

  Future<void> _reject() async {
    _rejected = true;
    await session.reject();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncomingRinging =
        _state == CallState.kRinging && session.direction == CallDirection.kIncoming;
    final ended = _state == CallState.kEnded;
    final remoteTitle = session.remoteUserId ?? '';

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // 頂部：對方 ID 與狀態（文案草案）。
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    remoteTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    callStateLabel(_state),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            // 媒體區：連線以後視訊（遠端大畫面＋本機小畫面）；音訊占位為頭像圓。
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _controlsVisible = !_controlsVisible),
                child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_remoteRenderer != null)
                    RTCVideoView(_remoteRenderer!, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
                  else
                    Icon(
                      _isVideoCall ? Icons.videocam_outlined : Icons.phone,
                      size: 64,
                      color: Colors.white70,
                    ),
                  if (_localRenderer != null && _isVideoCall && !ended)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 96,
                          height: 128,
                          child: RTCVideoView(_localRenderer!, mirror: true),
                        ),
                      ),
                    ),
                  // 批次 II⑦：控制列收合切換（人類拍板「只收合控制列」）。
                  // 點此鈕：控制列消失／跳出；不需最小化 App 即可切換可見性。
                  Positioned(
                    top: 8,
                    left: 8,
                    child: _roundButton(
                      tooltip: _controlsVisible ? '收合控制列' : '顯示控制列',
                      icon: _controlsVisible
                          ? Icons.visibility_off
                          : Icons.visibility,
                      onPressed: () =>
                          setState(() => _controlsVisible = !_controlsVisible),
                    ),
                  ),
                ],
              ),
              ),
            ),
            // 控制列（草案）：來電 __ 接聽／掛斷；進行中 __ 麥克風／攝影機／結束。
            // 批次 II⑦：收合時隱藏；收合狀態下僅保留右下角的「恢復」鈕（避免
            // 使用者找不到控制項）。
            if (_controlsVisible)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: isIncomingRinging
                      ? [
                          _roundButton(
                            tooltip: '掛斷（拒接）',
                            icon: Icons.call_end,
                            color: Colors.red,
                            onPressed: _reject,
                          ),
                          _roundButton(
                            tooltip: '接聽',
                            icon: Icons.call,
                            color: Colors.green,
                            onPressed: _answer,
                          ),
                        ]
                      : [
                          _roundButton(
                            tooltip: _micMuted ? '取消靜音' : '靜音',
                            icon: _micMuted ? Icons.mic_off : Icons.mic,
                            onPressed: ended ? null : _toggleMic,
                          ),
                          if (_isVideoCall)
                            _roundButton(
                              tooltip: _videoMuted ? '開啟攝影機' : '關閉攝影機',
                              icon: _videoMuted
                                  ? Icons.videocam_off
                                  : Icons.videocam,
                              onPressed: ended ? null : _toggleCamera,
                            ),
                          // 批次 III-b：前後鏡頭切換（人類指示）。僅視訊通話顯示。
                          if (_isVideoCall && !ended)
                            _roundButton(
                              tooltip: '切換鏡頭', // 文案草案
                              icon: Icons.cameraswitch_outlined,
                              onPressed: _switchCamera,
                            ),
                          // Suggestion #6＋批次十一次：放音裝置調整 → Discord 式輸出選單。
                          _roundButton(
                            tooltip: '選擇音訊輸出', // 文案草案
                            icon: _speakerOn ? Icons.volume_up : Icons.phone_in_talk,
                            onPressed: ended ? null : _showAudioOutputSheet,
                          ),
                          _roundButton(
                            tooltip: '子母畫面 (PiP)',
                            icon: Icons.picture_in_picture_alt,
                            onPressed: ended ? null : _enterPip,
                          ),
                          _roundButton(
                            tooltip: '結束通話',
                            icon: Icons.call_end,
                            color: Colors.red,
                            onPressed: ended ? null : _hangup,
                          ),
                        ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _roundButton(
                      tooltip: '顯示控制列',
                      icon: Icons.visibility,
                      onPressed: () =>
                          setState(() => _controlsVisible = true),
                    ),
                    if (!ended && !isIncomingRinging)
                      _roundButton(
                        tooltip: '結束通話',
                        icon: Icons.call_end,
                        color: Colors.red,
                        onPressed: _hangup,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _roundButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    // 文案／視覺待人類定稿；目前為 Material 3 最小樣式。
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: color,
        foregroundColor: onPressed == null
            ? null
            : (color != null ? Colors.white : null),
      ),
      icon: Icon(icon),
    );
  }
}
