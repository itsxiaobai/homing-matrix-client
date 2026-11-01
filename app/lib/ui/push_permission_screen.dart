// 1.10 Push notifications skeleton (no third-party dependency, no keys stored)
import 'package:flutter/material.dart';

typedef NotificationPermissionRequest = Future<bool> Function();

class PushPermissionScreen extends StatefulWidget {
  const PushPermissionScreen({
    super.key,
    this.requestPermission,
  });

  final NotificationPermissionRequest? requestPermission;

  @override
  State<PushPermissionScreen> createState() => _PushPermissionScreenState();
}

class _PushPermissionScreenState extends State<PushPermissionScreen> {
  String? _message;
  bool _busy = false;

  Future<void> _onRequest() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    bool granted = false;
    String? error;
    try {
      granted = await (widget.requestPermission ?? _defaultRequest)();
    } catch (_) {
      error = '權限請求失敗';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? (granted ? '已取得權限（實際推播需後續整合 FCM/APNs）' : '權限被拒絕');
    });
  }

  Future<bool> _defaultRequest() async {
    // Skeleton: actual permission request is handled by platform-level SDK/
    // FCM/APNs, not App privacy/account. No privacy token stored here.
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('通知設定')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('推送策略：C — 應用於後台自動輪詢（long-poll sync），不引第三方推播.'),
            const Text('本畫面僅 UX 骨架'),

            if (_message != null) Text(_message!),
            TextButton(
              onPressed: _busy ? null : _onRequest,
              child: Text(_busy ? '請求中…' : '請求通知權限'),
            ),
          ],
        ),
      ),
    );
  }
}
