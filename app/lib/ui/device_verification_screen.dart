// Task 1.5 — 1.5 skeleton (per AGENTS.md: Agent only provides UI architecture draft)
//
// ⚠️ 本 skeletons 未自行實作任何加密/金鑰流程。所有加密相關行為
//   必須由 matrix SDK 14.2.0 官方 API 處理（client.encryption.*），
//   並由 100% 人工審核與 sign-off（§五：Agent on encryption/key exchange **fail only**).
import 'package:flutter/material.dart';

typedef CryptoAction = Future<void> Function();

class DeviceVerificationScreen extends StatefulWidget {
  const DeviceVerificationScreen({
    super.key,
    this.bootstrapAction,
    this.verificationRequestAction,
  });

  final CryptoAction? bootstrapAction;
  final CryptoAction? verificationRequestAction;

  @override
  State<DeviceVerificationScreen> createState() =>
      _DeviceVerificationScreenState();
}

class _DeviceVerificationScreenState extends State<DeviceVerificationScreen> {
  String? _message;
  bool _busy = false;

  Future<void> _run(CryptoAction? action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String? error;
    try {
      await (action ?? _noOp)();
    } catch (_) {
      error = '驗證流程失敗，請檢查網路';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? '驗證流程已調用 SDK oficial 方法（需人工審核）';
    });
  }

  Future<void> _noOp() async {}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('裝置驗證（verification）')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('方式：交叉簽署（Cross-signing）／QR 掃描優先，emoji 備援，recovery key 最後手段。'),
            const Text('本 skeleton 僅 UI 架構，實作 entrusted to SDK high-level API (bootstrap / requestVerification).'),
            if (_message != null) Text(_message!, style: const TextStyle(color: Colors.red)),
            Row(
              children: [
                TextButton(
                  onPressed: _busy ? null : () => _run(widget.bootstrapAction),
                  child: Text(_busy ? '與 SDK 交換中…' : 'Bootstrap cross-signing'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _run(widget.verificationRequestAction),
                  child: const Text('開始 QR/Emoji 驗證'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
