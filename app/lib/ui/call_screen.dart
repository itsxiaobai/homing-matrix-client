// P2.15 提案（人類指示 2026-11-01）— 一對一通話畫面（草案，待人類設計定稿）。
// UI 骨架：來電（接聽／掛斷）→ 通話中（遠端大畫面＋本機小畫面、控鈕：靜音／攝影機／掛斷）。
// 電話緞帶與樣式全由人類定稿；本檔不引入任何音檔／logo（AGENTS.md）。
// 通話行為全部呼叫 SDK 官方 `CallSession` 方法；不寫任何加密／金鑰程式碼。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:matrix/matrix.dart';

import '../pip_helper.dart';
import '../voip/call_manager.dart';

/// 全螢幕通話畫面。`session` 由 CallManager 建立後注入。
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.session, required this.manager});

  final CallSession session;
  final CallManager manager;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallSession get session => widget.session;

  RTCVideoRenderer? _remoteRenderer;
  // SDK 內部型別 WrappedMediaStream 未被 package:matrix 匯出（不可命名），
  // 僅保存參照以判斷「同一 stream 不重綁」。屬 SDK 官方物件之參考。
  Object? _remoteStreamRef;
  RTCVideoRenderer? _localRenderer;
  Object? _localStreamRef;
  CallState _state = CallState.kFledgling;
  bool _micMuted = false;
  bool _videoMuted = false;
  StreamSubscription<CallState>? _stateSub;

  @override
  void initState() {
    super.initState();
    _state = session.state;
    _micMuted = session.isMicrophoneMuted;
    _videoMuted = session.isLocalVideoMuted;
    _stateSub = session.onCallStateChanged.stream.listen((s) {
      if (!mounted) {
        return;
      }
      setState(() {
        _state = s;
      });
      if (s == CallState.kConnected || s == CallState.kConnecting) {
        unawaited(_attachStreams());
      }
      if (s == CallState.kEnded) {
        // 結束後回關閉畫面（保留一瞬間讓人看到「已結束」）。
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      }
    });
    unawaited(_attachStreams());
  }

  @override
  void dispose() {
    _stateSub?.cancel();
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
    final muted = !_micMuted;
    await session.setMicrophoneMuted(muted);
    if (mounted) {
      setState(() => _micMuted = muted);
    }
  }

  Future<void> _toggleCamera() async {
    final muted = !_videoMuted;
    await session.setLocalVideoMuted(muted);
    if (mounted) {
      setState(() {
        _videoMuted = muted;
      });
    }
  }

  Future<void> _hangup() async {
    try {
      await session.hangup(reason: CallErrorCode.userHangup);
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
  }

  Future<void> _reject() async {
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
                ],
              ),
            ),
            // 控制列（草案）：來電 __ 接聽／掛斷；進行中 __ 麥克風／攝影機／結束。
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
