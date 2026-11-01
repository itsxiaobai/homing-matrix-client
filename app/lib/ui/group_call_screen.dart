// P2.15b（人類指示 2026-11-01）— 群組通話畫面（mesh，草案，待人類設計定稿）。
// 7 項功能：音量表（說話人高亮）、視訊關閉顯示頭像、參與者名稱、動態排版、螢幕分享、PiP 隱藏按鈕、參與者列表。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:matrix/matrix.dart';

import '../pip_helper.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../voip/call_manager.dart';

class GroupCallScreen extends StatefulWidget {
  const GroupCallScreen({super.key, required this.groupCall, required this.manager});

  final GroupCallSession groupCall;
  final CallManager manager;

  @override
  State<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends State<GroupCallScreen> {
  GroupCallSession get gc => widget.groupCall;
  MeshBackend get backend => gc.backend as MeshBackend;

  final List<WrappedMediaStream> _remoteStreams = [];
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  RTCVideoRenderer? _localRenderer;
  WrappedMediaStream? _localStreamRef;
  RTCVideoRenderer? _screenRenderer;

  bool _micMuted = false;
  bool _videoMuted = false;
  bool _screenSharing = false;
  bool _pipActive = false;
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
    _micMuted = backend.localUserMediaStream?.isAudioMuted() ?? false;
    _videoMuted = backend.localUserMediaStream?.isVideoMuted() ?? false;
    _remoteStreams.addAll(backend.userMediaStreams.where((s) => !s.isLocal()));
    _remoteStreams.addAll(backend.screenShareStreams.where((s) => !s.isLocal()));
    _addSub = backend.onStreamAdd.stream.listen((s) {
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
        if (e.state == GroupCallState.ended && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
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
    for (final s in _remoteStreams) {
      unawaited(_ensureRenderer(s));
    }
  }

  @override
  void dispose() {
    _addSub?.cancel();
    _removeSub?.cancel();
    _stateSub?.cancel();
    _speakerTimer?.cancel();
    WakelockPlus.disable();
    _localRenderer?.dispose();
    _screenRenderer?.dispose();
    for (final r in _remoteRenderers.values) {
      r.dispose();
    }
    super.dispose();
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
    if (s.stream == null || _remoteRenderers.containsKey(s.id)) return;
    final r = RTCVideoRenderer();
    await r.initialize();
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
    local.setAudioMuted(muted);
    if (mounted) setState(() => _micMuted = muted);
  }

  Future<void> _toggleCamera() async {
    final local = backend.localUserMediaStream;
    if (local == null) return;
    final muted = !_videoMuted;
    local.setVideoMuted(muted);
    if (mounted) setState(() => _videoMuted = muted);
  }

  Future<void> _toggleScreenShare() async {
    try {
      await backend.setScreensharingEnabled(gc, !_screenSharing, '');
      if (mounted) {
        setState(() => _screenSharing = !_screenSharing);
        // 螢幕分享期間保持螢幕常亮，避免系統回收 App
        if (_screenSharing) {
          await WakelockPlus.enable();
        } else {
          await WakelockPlus.disable();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('螢幕分享失敗：$e')));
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

  Future<void> _leave() async {
    try {
      await WakelockPlus.disable();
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
    final allStreams = [..._remoteStreams];
    // 本機畫面
    if (_localRenderer != null) {
      allStreams.insert(0, backend.localUserMediaStream!);
    }
    // 螢幕分享
    for (final s in backend.screenShareStreams.where((s) => !s.isLocal())) {
      if (!allStreams.any((x) => x.id == s.id)) allStreams.add(s);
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
                  Expanded(
                    child: Text(
                      '群組通話（${gc.participants.length} 人）',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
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
                            const Center(child: CircularProgressIndicator(color: Colors.white)),
                      ],
                    ),
            ),
            // 控制列（PiP 時隱藏）
            if (!_pipActive && _joined)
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
