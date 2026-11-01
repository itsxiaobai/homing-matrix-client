// Task 1.5 skeleton — new device setup flow（UI scaffold only）
import 'package:flutter/material.dart';

class NewDeviceSetupScreen extends StatefulWidget {
  const NewDeviceSetupScreen({
    super.key,
    this.onHasRecoveryKey,
    this.onNearbyDeviceVerification,
  });

  final Future<void> Function()? onHasRecoveryKey;
  final Future<void> Function()? onNearbyDeviceVerification;

  @override
  State<NewDeviceSetupScreen> createState() => _NewDeviceSetupScreenState();
}

class _NewDeviceSetupScreenState extends State<NewDeviceSetupScreen> {
  bool _busy = false;
  String? _message;

  Future<void> _run(Future<void> Function()? cb, String label) async {
    if (cb == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    String? error;
    try {
      await cb();
    } catch (_) {
      error = '$label 呼叫失敗';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? '$label 完成（需 SDK 官方流程）';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('新裝置建立')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('方式 A：輸入 recovery key（有回復能力直接恢復）'),
            const Text('方式 B：QR 掃描已驗證裝置，或 emoji SAS'),
            const Text('完成後新裝置加入信任根'),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : () => _run(widget.onHasRecoveryKey, '輸入 recovery key'),
              child: const Text('方式 A：輸入 recovery key'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _run(widget.onNearbyDeviceVerification, 'QR 驗證'),
              child: Text(_busy ? '處理中…' : '方式 B：QR code 優先'),
            ),
            if (_message != null) Text(_message!),
          ],
        ),
      ),
    );
  }
}
