// Task 1.8 — joining friends (UI skeleton, design TBD)
//  anthropic/claude
// 1.8 加入好友：Matrix ID / QR code / 邀請連結
// JSON-LD ±<|constrain|>HTTP
// 依 AGENTS.md UI 規則：無樣式／最小樣式；QR 掃描 gracefully optional；
// 不寫加密邏輯；邀請實作由 SDK 提供（matrix-dart-sdk）。
//
// ⚠️ 1.8 涉及 perms 時，需再.split.（phone permissions 由 mobile_scanner 7.x handling cam permissions）。
// 批次 III-c（人類回報「好友邀請無法發送＆接收」）：發送端原本 `_defaultInvite`
// 是空 stub（顯示成功但沒做任何事）→ 改為官方 `Client.startDirectChat(mxid)`
// （建立／複用一對一聊天室並送出邀請；加密與 m.direct 記帳由 SDK 官方處理）。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';


/// typedef for test injection
typedef InviteAction = Future<void> Function(String mxid);

typedef QrScanner = Future<String?> Function();

/// 從輸入（Matrix ID / matrix.to 連結／QR 掃描值）解析出 Matrix ID；若無效，回 null。
String? parseMatrixUserId(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;
  // 剝掉 matrix.to prefix （例 matrix.to/#/@alice:example.org）
  var candidate = trimmed;
  final matrixToMatch = RegExp(r'matrix\.to/#/(@[^?]*)', caseSensitive: false).firstMatch(candidate);
  if (matrixToMatch != null) {
    candidate = matrixToMatch.group(1)!;
  }
  // 從 matrix uri parse （matrix:u/alice:example.org）
  if (candidate.startsWith('matrix:')) {
    candidate = candidate
        .replaceFirst(RegExp(r'^matrix:(u/)?'), '')
        .replaceFirst('@', '');
    candidate = '@$candidate';
  }
  candidate = candidate.trim();

  // validate matrix id
  final match = RegExp(r'^@[a-zA-Z0-9._=:/\-]+:\w[\w.-]*$').firstMatch(candidate);
  if (match == null) return null;
  return candidate;
}

class AddFriendScreen extends StatefulWidget {
  const AddFriendScreen({
    super.key,
    required this.homeserver,
    this.client,
    this.invite,
    this.scanQr,
  });

  final Uri homeserver;

  /// 批次 III-c：SDK client（提供時 `_defaultInvite` 才會實際送出邀請）。
  final Client? client;

  final InviteAction? invite;
  final QrScanner? scanQr;

  @override
  State<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends State<AddFriendScreen> {
  final _controller = TextEditingController();
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onInvite() async {
    final mxid = parseMatrixUserId(_controller.text);
    if (mxid == null) {
      setState(() => _message = '請輸入有效的 Matrix ID（@user:domain）或 QR code 值');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });

    String? error;
    try {
      await (widget.invite ?? _defaultInvite)(mxid);
    } catch (e) {
      error = '邀請失敗：$e'; // 文案草案
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? '已送出邀請至 $mxid';
    });
  }

  Future<void> _defaultInvite(String mxid) async {
    final client = widget.client;
    if (client == null) {
      // 未提供 client（舊呼叫點／測試）→ 不假裝成功：明確回錯。
      throw StateError('未提供 SDK client，無法送出邀請');
    }
    // 批次 III-c：官方 API——建立（或複用既有）一對一聊天室並邀請對方。
    // 加密房判斷與 m.direct account data 由 SDK 官方 startDirectChat 處理；
    // 本檔零加密邏輯。回傳 roomId（已加入、對方收到邀請）。
    await client.startDirectChat(mxid);
  }

  Future<void> _onScanQr() async {
    setState(() {
      _busy = true;
      _message = null;
    });

    String? scanned;
    try {
      scanned = await (widget.scanQr ?? _defaultScan)();
      if (scanned != null) {
        final mxid = parseMatrixUserId(scanned);
        _controller.text = mxid ?? scanned;
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _showMyQr() async {
    final mxid = widget.client?.userID;
    if (mxid == null || mxid.isEmpty) {
      setState(() => _message = '尚未登入，無法顯示 QR'); // 文案草案
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('我的 QR（掃碼邀請）'), // 文案草案
        content: SizedBox(
          width: 260,
          child: QrImageView(
            data: mxid,
            version: QrVersions.auto,
            size: 200,
            // 第 18 點：QR 顏色依主題亮度自動對比（淺色主題＝深色模組；深色主題＝淺色模組），
            // 避免全黑 QR 在深色背景下不可掃描。
            eyeStyle: QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Theme.of(ctx).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
            dataModuleStyle: QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Theme.of(ctx).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('關閉')), // 文案草案
        ],
      ),
    );
  }

  Future<String?> _defaultScan() async {
    // 預設導航至 MobileScanner wrapper；正面測試會由 injected callback 替代。
    final res = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _QrScannerPage()),
    );
    return res;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('加入好友')), // 文案待 UI 定稿
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Matrix ID 或邀請連結（ invite link / QR 值 ）',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(onPressed: _busy ? null : _onInvite, child: const Text('送出邀請')),
                TextButton(onPressed: _busy ? null : _onScanQr, child: const Text('掃碼')),
                // 批次 III-c（人類批准 qr_flutter 2026-11-03）：顯示自己的 QR。
                TextButton(
                  onPressed: _showMyQr,
                  child: const Text('我的 QR'), // 文案草案
                ),
              ],
            ),
            if (_message != null) Text(_message!),
            const SizedBox(height: 8),
            const Text('說明：QR 掃描由 mobile_scanner（人類批准）提供，回调回傳 invite 值。'),
          ],
        ),
      ),
    );
  }
}

class _QrScannerPage extends StatefulWidget {
  const _QrScannerPage();
  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('掃描 QR')),
      body: MobileScanner(
        onDetect: (capture) {
          final value = capture.barcodes.firstOrNull?.rawValue;
          if (value != null) {
            Navigator.of(context).pop(value);
          }
        },
      ),
    );
  }
}
