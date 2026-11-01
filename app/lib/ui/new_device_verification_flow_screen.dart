// Task 1.15 skeleton — New device verification UX（QR priority, emoji fallback, recovery key last resort）
import 'package:flutter/material.dart';

typedef NewDeviceQrScanner = Future<String?> Function();
typedef NewDeviceEmojiVerify = Future<void> Function(String code);

class NewDeviceVerificationFlowScreen extends StatefulWidget {
  const NewDeviceVerificationFlowScreen({
    super.key,
    this.qrScanner,
    this.emojiVerify,
    this.recoveryKey,
    this.onComplete,
  });

  final NewDeviceQrScanner? qrScanner;
  final NewDeviceEmojiVerify? emojiVerify;
  final Future<void> Function(String value)? recoveryKey;
  final VoidCallback? onComplete;

  @override
  State<NewDeviceVerificationFlowScreen> createState() => _NewDeviceVerificationFlowScreenState();
}

class _NewDeviceVerificationFlowScreenState extends State<NewDeviceVerificationFlowScreen> {
  final _emojiController = TextEditingController();
  final _recoveryController = TextEditingController();
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _emojiController.dispose();
    _recoveryController.dispose();
    super.dispose();
  }

  Future<String?> _defaultQr() async { return null; }

  Future<void> _onQrScan() async {
    setState(() { _busy = true; _message = null; });
    try {
      final value = await (widget.qrScanner ?? _defaultQr)();
      if (value == null) {
        _message = '未扫到信息';
      } else {
        _message = '掃描成功：$value（SDK official flow needed）';
      }
    } catch (_) {
      _message = 'QR scan fail';
    }
    if (mounted) setState(() { _busy = false; });
  }

  Future<void> _onEmoji() async {
    setState(() { _busy = true; _message = null; });
    final c = _emojiController.text.trim();
    if (c.isEmpty) {
      _message = '請輸入 emoji/SAS';
    } else {
      String? err;
      try {
        await (widget.emojiVerify ?? (v) async {})(c);
      } catch (_) { err = 'emoji verify fail'; }
      _message = err ?? '已调用 emoji verify (official)';
    }
    if (mounted) setState(() { _busy = false; });
  }

  Future<void> _onRecovery() async {
    setState(() { _busy = true; _message = null; });
    final v = _recoveryController.text.trim();
    String? err;
    if (v.isEmpty) {
      err = '请输入 recovery key';
    } else {
      try {
        await (widget.recoveryKey ?? (k) async {}) (v);
      } catch (_) { err = 'recovery fail'; }
      err ??= 'Recovery key done (SDK official)';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _message = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('新裝置驗證（UX skeleton）')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('優先順序：QR code → emoji SAS → recovery key'),
            TextButton(
              onPressed: _busy ? null : _onQrScan,
              child: const Text('优先：扫描 QR'),
            ),
            TextField(
              controller: _emojiController,
              decoration: const InputDecoration(labelText: 'emoji/SAS'),
            ),
            TextButton(
              onPressed: _busy ? null : _onEmoji,
              child: const Text('備援：emoji'),
            ),
            TextField(
              controller: _recoveryController,
              decoration: const InputDecoration(labelText: 'recovery key（最後手段）'),
            ),
            TextButton(
              onPressed: _busy ? null : _onRecovery,
              child: const Text('最後：輸入 recovery key'),
            ),
            if (_message != null) Text(_message!),
          ],
        ),
      ),
    );
  }
}
