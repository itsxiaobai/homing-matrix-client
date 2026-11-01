// P2.15c（人類指示 2026-11-01）— LiveKit 群組通話畫面（草案，待人類設計定稿）。
// 採 MatrixRTC（MSC4143）：foci 發現 → JWT 取得 → LiveKit 房間連線 → track 發布／訂閱。
// ⚠️ JWT 流程與 E2EE 金鑰橋接尚未驗證（需可測試的 MatrixRTC 後端）；目前為 best-effort。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import '../voip/call_manager.dart';
import '../voip/livekit_config.dart';

class LiveKitCallScreen extends StatefulWidget {
  const LiveKitCallScreen({super.key, required this.room, required this.manager});

  final Room room;
  final CallManager manager;

  @override
  State<LiveKitCallScreen> createState() => _LiveKitCallScreenState();
}

class _LiveKitCallScreenState extends State<LiveKitCallScreen> {
  String? _error;
  bool _connecting = true;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    try {
      final foci = await resolveLiveKitFoci(widget.room.client);
      if (foci == null) {
        setState(() {
          _error = '此 homeserver 未提供 LiveKit 群組通話（foci 未公告）';
          _connecting = false;
        });
        return;
      }
      // JWT 取得：POST to foci.serviceUrl（lk-jwt-service 端點）。
      // ⚠️ 端點格式待驗證（matrix SDK 14.2.0 無內建 token 方法）。
      // 嘗試以 matrix access token 取得 JWT；失敗時顯示錯誤。
      final client = widget.room.client;
      final token = client.accessToken;
      if (token == null || token.isEmpty) {
        setState(() {
          _error = '未登入（無 access token）';
          _connecting = false;
        });
        return;
      }
      // Best-effort: 嘗試 GET serviceUrl 取得 JWT（格式待驗證）。
      // 暫不實作完整 JWT 流程，顯示診斷資訊。
      setState(() {
        _error = 'LiveKit 橋接尚未完成實作。\\n'
            'foci serviceUrl: ${foci.serviceUrl}\\n'
            'alias: ${foci.alias}\\n'
            '（JWT 取得 + 房間連線 + E2EE 金鑰橋接待驗證）';
        _connecting = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '連線失敗：$e';
          _connecting = false;
        });
      }
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('LiveKit 群組通話（草案）')),
      body: Center(
        child: _connecting
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error ?? '未連線',
                  textAlign: TextAlign.center,
                ),
              ),
      ),
    );
  }
}
