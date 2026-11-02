// P2.15b（人類指示 2026-11-01）— 群組通話畫面（mesh，草案，待人類設計定稿）。
// 7 項功能：音量表（說話人高亮）、視訊關閉顯示頭像、參與者名稱、動態排版、螢幕分享、PiP 隱藏按鈕、參與者列表。
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:matrix/matrix.dart';
import 'package:pip/pip.dart' show PipState;

import '../pip_helper.dart';
import '../call_log.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../voip/call_manager.dart';

class GroupCallScreen extends StatefulWidget {
  const GroupCallScreen({super.key, required this.groupCall, required this.manager});

  final GroupCallSession groupCall;
  final CallManager manager;

  @override
  State<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends State<GroupCallScreen> with WidgetsBindingObserver {
  GroupCallSession get gc => widget.groupCall;
  MeshBackend get backend => gc.backend as MeshBackend;

  final List<WrappedMediaStream> _remoteStreams = [];
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  RTCVideoRenderer? _localRenderer;
  WrappedMediaStream? _localStreamRef;
  RTCVideoRenderer? _screenRenderer;
  StreamSubscription<MediaStream>? _localStreamChangedSub;

  bool _micMuted = false;
  bool _videoMuted = false;
  bool _screenSharing = false;
  bool _controlsVisible = true;
  DateTime? _callStartedAt;
  bool _callLogged = false;
  bool _pipActive = false;
  bool _wasInPip = false;
  GroupCallState _state = GroupCallState.localCallFeedUninitialized;
  CallParticipant? _activeSpeaker;

  StreamSubscription<WrappedMediaStream>? _addSub;
  StreamSubscription<WrappedMediaStream>? _removeSub;
  StreamSubscription<MatrixRTCCallEvent>? _stateSub;
  Timer? _speakerTimer;

  @override
  void initState() {
    super.initState();
    _state = gc.state;
    _callStartedAt = DateTime.now();
    WidgetsBinding.instance.addObserver(this);
    _micMuted = backend.localUserMediaStream?.isAudioMuted() ?? false;
    _videoMuted = backend.localUserMediaStream?.isVideoMuted() ?? false;
    _remoteStreams.addAll(backend.userMediaStreams.where((s) => !s.isLocal()));
    _remoteStreams.addAll(backend.screenShareStreams.where((s) => !s.isLocal()));
    _addSub = backend.onStreamAdd.stream.listen((s) {
      if (s.isLocal()) return; // 批次 II-e：本地串流不加入遠端列表（避免自己出現兩次）。
      if (mounted && !_remoteStreams.any((x) => x.id == s.id)) {
        setState(() => _remoteStreams.add(s));
      }
      unawaited(_ensureRenderer(s));
    });
    _removeSub = backend.onStreamRemoved.stream.listen((s) {
      if (mounted) {
        setState(() => _remoteStreams.removeWhere((x) => x.id == s.id));
        _remoteRenderers.remove(s.id)?.dispose();
      }
    });
    _stateSub = gc.matrixRTCEventStream.stream.listen((e) {
      if (e is GroupCallStateChanged && mounted) {
        setState(() => _state = e.state);
        if (e.state == GroupCallState.ended) {
          unawaited(_logGroupCall('completed'));
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        }
      }
    });
    _speakerTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      final sp = backend.activeSpeaker;
      if (sp != _activeSpeaker) {
        setState(() => _activeSpeaker = sp);
      }
    });
    unawaited(_attachLocal());
    // 批次 II-f：相機關閉後重新開啟時 SDK 會 onStreamChanged（新增視訊 track），
    // 需重新綁定渲染器，否則參與者畫面卡在轉圈。
    final localWrapped = backend.localUserMediaStream;
    if (localWrapped != null && localWrapped.stream != null) {
      _localStreamChangedSub = localWrapped.onStreamChanged.stream.listen((stream) {
        if (!mounted || stream == null) return;
        unawaited(_rebindLocalRenderer(stream, localWrapped));
      });
    }
    for (final s in _remoteStreams) {
      unawaited(_ensureRenderer(s));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_wasInPip && !_pipActive && _joined) {
      unawaited(_autoEnterPip());
    }
    if (state == AppLifecycleState.resumed && _pipActive) {
      // 退出 PiP 後恢復按鈕。
      if (mounted) setState(() { _pipActive = false; _controlsVisible = true; });
    }
  }

  Future<void> _autoEnterPip() async {
    final ok = await PipHelper.enter();
    if (ok && mounted) {
      setState(() { _wasInPip = true; _pipActive = true; _controlsVisible = false; });
      unawaited(_startCallForegroundService());
    }
  }

  Future<void> _startCallForegroundService() async {
    try { await const MethodChannel('ring/call_service').invokeMethod('start'); } catch (_) {}
  }

  Future<void> _stopCallForegroundService() async {
    try { await const MethodChannel('ring/call_service').invokeMethod('stop'); } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(PipHelper.unregisterObserver());
    unawaited(_stopCallForegroundService());
    _addSub?.cancel();
    _removeSub?.cancel();
    _localStreamChangedSub?.cancel();
    _stateSub?.cancel();
    _speakerTimer?.cancel();
    WakelockPlus.disable();
    if (_screenSharing) {
      // 批次 II-b：確保前景服務關閉。
      try {
        const MethodChannel('ring/screen_capture').invokeMethod('stop');
      } catch (_) {}
    }
    try { widget.manager.clearGroupCall(gc); } catch (_) {}
    unawaited(_logGroupCall('completed'));
    _localRenderer?.dispose();
    _screenRenderer?.dispose();
    for (final r in _remoteRenderers.values) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _rebindLocalRenderer(MediaStream stream, WrappedMediaStream localWrapped) async {
    await _localRenderer?.dispose();
    final r = RTCVideoRenderer();
    try {
      await r.initialize();
    } catch (_) {
      await r.dispose();
      return;
    }
    r.srcObject = stream;
    if (!mounted) {
      await r.dispose();
      return;
    }
    setState(() {
      _localStreamRef = localWrapped;
      _localRenderer = r;
    });
  }

  Future<void> _attachLocal() async {
    final local = backend.localUserMediaStream;
    if (local == null || local.stream == null) return;
    if (identical(_localStreamRef, local)) return;
    await _localRenderer?.dispose();
    final r = RTCVideoRenderer();
    await r.initialize();
    r.srcObject = local.stream;
    if (mounted) {
      setState(() {
        _localStreamRef = local;
        _localRenderer = r;
      });
    } else {
      await r.dispose();
    }
  }

  Future<void> _ensureRenderer(WrappedMediaStream s) async {
    if (_remoteRenderers.containsKey(s.id)) return;
    if (s.stream == null) {
      // 批次 II-g：串流尚未就緒時監聽 onStreamChanged 重試，避免永久轉圈。
      s.onStreamChanged.stream.listen((stream) {
        if (stream != null && !_remoteRenderers.containsKey(s.id) && mounted) {
          unawaited(_ensureRenderer(s));
        }
      });
      return;
    }
    final r = RTCVideoRenderer();
    try {
      await r.initialize();
    } catch (_) {
      await r.dispose();
      return;
    }
    r.srcObject = s.stream;
    if (mounted) {
      setState(() => _remoteRenderers[s.id] = r);
    } else {
      await r.dispose();
    }
  }

  bool get _joined => _state == GroupCallState.entered ||
      _state == GroupCallState.entering ||
      _state == GroupCallState.leaving;

  Future<void> _join() async {
    try {
      await gc.enter();
      unawaited(_startCallForegroundService());
      if (mounted) {
        setState(() => _state = gc.state);
        unawaited(_attachLocal());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('加入失敗：$e')));
      }
    }
  }

  Future<void> _toggleMic() async {
    final local = backend.localUserMediaStream;
    if (local == null) return;
    final muted = !_micMuted;
    try {
      await backend.setDeviceMuted(gc, muted, MediaInputKind.audioinput);
      if (mounted) setState(() => _micMuted = muted);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切換麥克風失敗：$e')));
      }
    }
  }

  Future<void> _toggleCamera() async {
    final local = backend.localUserMediaStream;
    if (local == null) return;
    final muted = !_videoMuted;
    try {
      await backend.setDeviceMuted(gc, muted, MediaInputKind.videoinput);
      if (mounted) setState(() => _videoMuted = muted);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切換攝影機失敗：$e')));
      }
    }
  }

  Future<void> _toggleScreenShare() async {
    // 批次 II-b：Android 14+ MediaProjection 需前景服務，先啟動再擷取。
    if (!_screenSharing) {
      try {
        await const MethodChannel('ring/screen_capture').invokeMethod('start');
      } on PlatformException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('無法啟動螢幕分享服務：${e.message}')),
          );
        }
        return;
      }
    }
    try {
      await backend.setScreensharingEnabled(gc, !_screenSharing, '');
      if (mounted) {
        setState(() => _screenSharing = !_screenSharing);
        // 螢幕分享期間保持螢幕常亮，避免系統回收 App
        if (_screenSharing) {
          await WakelockPlus.enable();
        } else {
          await WakelockPlus.disable();
          await const MethodChannel('ring/screen_capture').invokeMethod('stop');
          if (mounted) setState(() => _controlsVisible = true);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('螢幕分享失敗：$e')));
        // 失敗時確保前景服務關閉、控制列恢復。
        try {
          await const MethodChannel('ring/screen_capture').invokeMethod('stop');
        } catch (_) {}
        if (mounted) setState(() => _controlsVisible = true);
      }
    }
  }

  Future<void> _enterPip() async {
    final ok = await PipHelper.enter();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('此裝置不支援 PiP')),
      );
    } else if (mounted) {
      setState(() => _pipActive = true);
    }
  }

  Future<void> _logGroupCall(String outcome) async {
    if (_callLogged) return;
    _callLogged = true;
    final started = _callStartedAt ?? DateTime.now();
    final duration = DateTime.now().difference(started).inMilliseconds;
    final room = gc.room;
    final name = room.name.isNotEmpty ? room.name : room.id;
    await CallLog.add(
      direction: 'group',
      peerId: room.id,
      peerName: name,
      roomId: room.id,
      isGroup: true,
      startedAt: started,
      durationMs: duration < 0 ? 0 : duration,
      outcome: outcome,
    );
  }

  Future<void> _leave() async {
    try {
      await WakelockPlus.disable();
      await _logGroupCall('completed');
      await _stopCallForegroundService();
      await widget.manager.leaveGroupCall();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('離開失敗：$e')));
      }
    }
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _showParticipants() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('參與者（${gc.participants.length}）', style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final p in gc.participants)
              ListTile(
                leading: CircleAvatar(child: Text(_initial(p.userId))),
                title: Text(_displayName(p.userId)),
                subtitle: Text(p.isLocal ? '（我）' : p.userId),
              ),
          ],
        ),
      ),
    );
  }

  String _displayName(String userId) {
    final at = userId.indexOf(':');
    final local = at > 0 ? userId.substring(1, at) : userId;
    return local;
  }

  String _initial(String userId) {
    final name = _displayName(userId);
    return name.isEmpty ? '?' : name[0].toUpperCase();
  }

  bool _isSpeaking(CallParticipant? p) {
    if (p == null || _activeSpeaker == null) return false;
    return p.userId == _activeSpeaker!.userId && p.deviceId == _activeSpeaker!.deviceId;
  }

  bool _hasVideo(WrappedMediaStream s) {
    try {
      return !s.videoMuted && (s.stream?.getVideoTracks().isNotEmpty ?? false);
    } catch (_) {
      return !s.videoMuted;
    }
  }

  int _crossAxisCount(int n) {
    if (n <= 1) return 1;
    if (n <= 4) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final screenShares = backend.screenShareStreams.where((s) => !s.isLocal()).toList();
    final allStreams = <WrappedMediaStream>[];
    final seenIds = <String>{};
    // 批次 II-e：螢幕分享優先（分享中時先放分享串流）。
    for (final s in screenShares) {
      if (seenIds.add(s.id)) allStreams.add(s);
    }
    // 本機畫面
    if (_localRenderer != null && backend.localUserMediaStream != null) {
      if (seenIds.add(backend.localUserMediaStream!.id)) {
        allStreams.insert(0, backend.localUserMediaStream!);
      }
    }
    // 遠端
    for (final s in _remoteStreams) {
      if (seenIds.add(s.id)) allStreams.add(s);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // 頂部：標題 + 參與者數
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _GroupAvatar(room: gc.room),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          gc.room.name.isNotEmpty ? gc.room.name : gc.room.id,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '群組通話（${gc.participants.length} 人）',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  if (!_pipActive) ...[
                    IconButton(
                      tooltip: '參與者',
                      onPressed: _showParticipants,
                      icon: const Icon(Icons.people, color: Colors.white),
                    ),
                  ],
                ],
              ),
            ),
            // 媒體區
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _controlsVisible = !_controlsVisible),
                child: !_joined
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '群組通話（${gc.participants.length} 人）',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _join,
                            icon: const Icon(Icons.call),
                            label: const Text('加入通話'),
                          ),
                        ],
                      ),
                    )
                  : (_screenSharing && screenShares.isNotEmpty)
                      ? Column(
                          children: [
                            // 批次 II-e：分享畫面優先（大面積）。
                            Expanded(
                              flex: 3,
                              child: _remoteRenderers[screenShares.first.id] != null
                                  ? _VideoTile(
                                      renderer: _remoteRenderers[screenShares.first.id]!,
                                      label: '螢幕分享',
                                      speaking: false,
                                      hasVideo: true,
                                      avatarFallback: false,
                                    )
                                  : const Center(child: Icon(Icons.person, color: Colors.white54, size: 40)),
                            ),
                            // 參與者縮圖列。
                            SizedBox(
                              height: 88,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  if (_localRenderer != null)
                                    SizedBox(
                                      width: 96,
                                      child: _VideoTile(
                                        renderer: _localRenderer!,
                                        label: '我',
                                        speaking: _isSpeaking(gc.localParticipant),
                                        hasVideo: !_videoMuted,
                                        avatarFallback: true,
                                      ),
                                    ),
                                  for (final s in _remoteStreams)
                                    if (_remoteRenderers[s.id] != null)
                                      SizedBox(
                                        width: 96,
                                        child: _VideoTile(
                                          renderer: _remoteRenderers[s.id]!,
                                          label: _displayName(s.participant.userId),
                                          speaking: _isSpeaking(s.participant),
                                          hasVideo: _hasVideo(s),
                                          avatarFallback: true,
                                        ),
                                      ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : GridView.count(
                          crossAxisCount: _crossAxisCount(allStreams.length.clamp(1, 9)),
                          children: [
                            // 本機
                            if (_localRenderer != null)
                              _VideoTile(
                                renderer: _localRenderer!,
                                label: '我',
                                speaking: _isSpeaking(gc.localParticipant),
                                hasVideo: !_videoMuted,
                                avatarFallback: true,
                              ),
                            // 遠端
                            for (final s in _remoteStreams)
                              if (_remoteRenderers[s.id] != null)
                                _VideoTile(
                                  renderer: _remoteRenderers[s.id]!,
                                  label: _displayName(s.participant.userId),
                                  speaking: _isSpeaking(s.participant),
                                  hasVideo: _hasVideo(s),
                                  avatarFallback: true,
                                )
                              else
                                const Center(child: Icon(Icons.person, color: Colors.white54, size: 40)),
                          ],
                        ),
              ),
            ),
            // 控制列（PiP 時隱藏）
            if (_controlsVisible && !_pipActive && _joined)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton.filled(
                      tooltip: _micMuted ? '取消靜音' : '靜音',
                      onPressed: _toggleMic,
                      icon: Icon(_micMuted ? Icons.mic_off : Icons.mic),
                    ),
                    IconButton.filled(
                      tooltip: _videoMuted ? '開啟攝影機' : '關閉攝影機',
                      onPressed: _toggleCamera,
                      icon: Icon(_videoMuted ? Icons.videocam_off : Icons.videocam),
                    ),
                    IconButton.filled(
                      tooltip: _screenSharing ? '停止分享' : '分享螢幕',
                      onPressed: _toggleScreenShare,
                      icon: Icon(_screenSharing ? Icons.stop_screen_share : Icons.screen_share),
                    ),
                    IconButton.filled(
                      tooltip: '子母畫面 (PiP)',
                      onPressed: _enterPip,
                      icon: const Icon(Icons.picture_in_picture_alt),
                    ),
                    IconButton.filled(
                      tooltip: '離開通話',
                      style: IconButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: _leave,
                      icon: const Icon(Icons.call_end, color: Colors.white),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 單一視訊 tile：視訊關閉時顯示頭像 + 名稱疊加 + 說話高亮。
class _VideoTile extends StatelessWidget {
  const _VideoTile({
    required this.renderer,
    required this.label,
    required this.speaking,
    required this.hasVideo,
    this.avatarFallback = false,
  });

  final RTCVideoRenderer renderer;
  final String label;
  final bool speaking;
  final bool hasVideo;
  final bool avatarFallback;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        border: speaking ? Border.all(color: Colors.greenAccent, width: 3) : null,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasVideo)
            RTCVideoView(renderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          else
            Center(
              child: CircleAvatar(
                radius: 32,
                child: Text(
                  label.isEmpty ? '?' : label[0].toUpperCase(),
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            ),
          // 名稱（左下角）
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                label,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
          // 音量表（說話時顯示綠色圓點）
          if (speaking)
            const Positioned(
              right: 8,
              top: 8,
              child: Icon(Icons.volume_up, color: Colors.greenAccent, size: 20),
            ),
        ],
      ),
    );
  }
}

/// 群組通話標頭頭像（草案）：有 avatar mxc 時載入（含認證媒體 header），
/// 否則顯示房間名首字。
class _GroupAvatar extends StatelessWidget {
  const _GroupAvatar({required this.room});

  final Room room;

  Uri? _safeAvatar() {
    try {
      return room.avatar;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = room.name.isNotEmpty ? room.name : room.id;
    final first = title.runes.isEmpty ? null : String.fromCharCode(title.runes.first);
    final avatar = _safeAvatar();
    if (avatar == null) {
      return CircleAvatar(child: Text(first ?? '?'));
    }
    return FutureBuilder<(Uri, bool)>(
      future: () async {
        final uri = await avatar.getThumbnailUri(room.client, width: 64, height: 64);
        final auth = await room.client.authenticatedMediaSupported();
        return (uri, auth);
      }(),
      builder: (context, snap) {
        if (snap.hasData) {
          final (uri, auth) = snap.data!;
          return CircleAvatar(
            backgroundImage: NetworkImage(
              uri.toString(),
              headers: auth
                  ? <String, String>{'authorization': 'Bearer ${room.client.accessToken}'}
                  : null,
            ),
          );
        }
        return CircleAvatar(child: Text(first ?? '?'));
      },
    );
  }
}
