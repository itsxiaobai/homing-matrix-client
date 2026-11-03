// UI 重構（依人類 LINE_ref 標註，2026-11-01／批次 III-b 2026-11-03）— 設定頁。
// 依人類注記參考圖（new_ref/…210223_labeled.png）分區：
//   Profile 區（頭像＋更換頭像）／個人資訊／一般／App info（原始碼 GitHub）。
// 人類注記中**劃掉不採用**的項目（Premium／轉移 QR／帳號轉移／App icon／
// Coins／Home／Labs／About）不複製。LINE 品牌識別不模仿；顏色一律 RING seed。
// 只列**既有**任務畫面；人類保留了但 RING 尚無實作的項目（隱私／語言／通話），
// 以「尚未提供」骨架殼標示草案，不灌水假功能。
// 草案，待人類設計定稿。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:matrix/matrix.dart';

import 'account_disable_screen.dart';
import 'appearance_screen.dart';
import 'data_export_screen.dart';
// 兩個裝置畫面皆定義同名 DeviceView；settings 只用 device_management 的型別。
import 'device_listing_screen.dart' hide DeviceView;
import 'device_management_screen.dart';
import 'device_verification_screen.dart';
import 'key_backup_recovery_screen.dart';
import 'message_search_screen.dart';
import 'multi_device_login_screen.dart';
import 'push_permission_screen.dart';

/// 登出出口（供測試注入；預設 SDK `Client.logout`，成功後 popUntil 首頁）。
typedef SettingsLogout = Future<void> Function(Client client);

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.client, this.onLogout});

  final Client client;
  final SettingsLogout? onLogout;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loggingOut = false;
  // 批次 III-b：自己頭像縮圖（官方 fetchOwnProfile→getThumbnailUri＋認證媒體）。
  (Uri, bool)? _profileAvatar;
  // 批次第 3 點：自訂顯示名稱。
  String? _profileDisplayName;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  /// 批次 III-b＋第 3 點：官方 fetchOwnProfile → 取得 avatar 與 displayName。
  Future<void> _loadProfile() async {
    try {
      final profile = await widget.client.fetchOwnProfile();
      if (mounted) {
        setState(() {
          _profileDisplayName = profile.displayName;
        });
      }
      final url = profile.avatarUrl;
      if (url == null) {
        return;
      }
      final thumb = await url.getThumbnailUri(widget.client, width: 96, height: 96);
      final auth = await widget.client.authenticatedMediaSupported();
      if (mounted) {
        setState(() => _profileAvatar = (thumb, auth));
      }
    } on Object {
      // 失敗→保持 null
    }
  }

  /// 批次 III-b（人類回報「更換使用者頭像」）：
  /// image_picker 選圖（既有依賴）→ 官方 `Client.setAvatar(MatrixFile)`。
  /// （SDK 內部＝uploadContent＋setProfileField；本檔零加密／協定邏輯。）
  Future<void> _changeAvatar() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 85,
      );
      if (picked == null || !mounted) {
        return;
      }
      final bytes = await picked.readAsBytes();
      await widget.client.setAvatar(
        MatrixFile(bytes: bytes, name: picked.name),
      );
      if (mounted) {
        setState(() => _loadProfile());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('頭像已更新')), // 文案草案
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('更換頭像失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 批次第 3 點：自訂顯示名稱（官方 `setProfileField` 設定 display_name）。
  Future<void> _changeDisplayName() async {
    final controller = TextEditingController(text: _profileDisplayName ?? '');
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('設定顯示名稱'), // 文案草案
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '顯示名稱'), // 文案草案
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('儲存'), // 文案草案
          ),
        ],
      ),
    );
    if (newName == null || newName == _profileDisplayName || !mounted) {
      return;
    }
    try {
      await widget.client.setProfileField(
        widget.client.userID!,
        'displayname',
        {'displayname': newName.isEmpty ? null : newName},
      );
      await _loadProfile();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('顯示名稱已更新')), // 文案草案
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('更新顯示名稱失敗：$e')), // 文案草案
        );
      }
    }
  }

  Future<void> _onLogout() async {
    if (_loggingOut) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('登出'), // 文案待人類定稿
        content: const Text('確定要登出此裝置？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('登出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _loggingOut = true);
    try {
      await (widget.onLogout ?? (c) => c.logout())(widget.client);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('登出失敗：$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
      }
    }
  }

  void _open(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    return Scaffold(
      appBar: AppBar(title: const Text('設定')), // 文案待人類定稿
      body: ListView(
        children: [
          // 批次 III-b：Profile 區（依人類注記參考圖；頭像＋ID＋更換頭像）。
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                FutureBuilder<(Uri, bool)?>(
                  future: _profileAvatar == null ? null : Future.value(_profileAvatar),
                  builder: (context, snap) {
                    if (snap.hasData) {
                      final (uri, auth) = snap.data!;
                      return Stack(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundImage: NetworkImage(
                              uri.toString(),
                              headers: auth
                                  ? <String, String>{
                                      'authorization':
                                          'Bearer ${widget.client.accessToken}',
                                    }
                                  : null,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: InkWell(
                              onTap: () => unawaited(_changeAvatar()),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.photo_camera,
                                    size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    }
                    return Stack(
                      children: [
                        // 第 6 點根因：沒有頭像（或抓取失敗）時原本走此 fallback，
                        // 但 fallback 沒有相機按鈕 → 「更換頭像」入口不存在。
                        // 統一提供相機徽章（點擊即 `_changeAvatar`）。
                        const CircleAvatar(
                            radius: 28, child: Icon(Icons.person)),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: InkWell(
                            onTap: () => unawaited(_changeAvatar()),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.photo_camera,
                                  size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 批次第 3 點：顯示自訂名稱（顯示名稱），無則顯示 userID。
                      InkWell(
                        onTap: () => unawaited(_changeDisplayName()),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _profileDisplayName != null &&
                                      _profileDisplayName!.isNotEmpty
                                  ? _profileDisplayName!
                                  : '個人名稱（未設定）', // 文案草案
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.client.userID ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final section in sections) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                section.title,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            for (final entry in section.entries)
              ListTile(
                leading: Icon(entry.icon),
                title: Text(entry.label),
                onTap: entry.onTap,
              ),
          ],
        ],
      ),
    );
  }

  /// 批次 III-c：密碼輸入框（遮罩；僅當 server 要求 UIA 重認證時顯示）。
  Future<String?> _askPassword(String deviceName) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('請重新輸入密碼'), // 文案草案
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('登出裝置「$deviceName」需要密碼確認（官方安全驗證）。'), // 文案草案
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: '密碼（本機，不儲存）'), // 文案草案
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('確認'), // 文案草案
          ),
        ],
      ),
    );
  }

  /// 批次 III-c：官方 UIA 密碼重認證（SDK `uiaRequestBackground`＋
  /// `onUiaRequest` waitForUser → `UiaRequest.completeStage`）。
  /// spec：type m.login.password ＋ identifier(m.id.user)＋password。
  /// 只處理密碼型 stage；SSO 等其他 stage 不支援（會失敗並顯示訊息）。
  Future<void> _deleteDeviceWithUia(Client client, String deviceId, String password) async {
    final sub = client.onUiaRequest.stream.listen((uia) async {
      if (uia.state != UiaRequestState.waitForUser) {
        return;
      }
      try {
        await uia.completeStage(
          AuthenticationData(
            type: AuthenticationTypes.password,
            session: uia.session,
            additionalFields: <String, Object?>{
              'identifier': <String, Object?>{
                'type': AuthenticationIdentifierTypes.userId,
                'user': client.userID ?? '',
              },
              'password': password,
            },
          ),
        );
      } catch (_) {
        // completeStage 失敗會由 uiaRequestBackground 以 fail 結束 → caller 顯示。
      }
    });
    try {
      await client.uiaRequestBackground<void>(
        (auth) => client.deleteDevice(deviceId, auth: auth),
      );
    } finally {
      await sub.cancel();
    }
  }

  List<({String title, List<_SettingsEntry> entries})> _sections() {
    final client = widget.client;
    _SettingsEntry deviceMgmt() => _SettingsEntry(
          icon: Icons.devices,
          label: '裝置管理', // 1.14（遠端登出裝置）→「帳號」（人類注記「Account」）
          onTap: () => _open(
            DeviceManagementScreen(
              loadDevices: () async {
                // 官方 API：getDevices() 回傳可為 null → 以空清單保底。
                final devices = await client.getDevices() ?? const <Device>[];
                return [
                  for (final d in devices)
                    DeviceView(
                      id: d.deviceId,
                      displayName: d.displayName ?? d.deviceId,
                      lastSeen: (d.lastSeenTs != null)
                          ? DateTime.fromMillisecondsSinceEpoch(d.lastSeenTs!)
                              .toLocal()
                              .toString()
                          : '',
                      // 批次 III-c：SDK `client.deviceID` → 本裝置徽章。
                      isCurrent: d.deviceId == client.deviceID,
                    ),
                ];
              },
              // 批次 III-c：遠端登出＋官方 UIA（Synapse 要求密碼重認證時，
              // 提示輸入密碼後以 `uiaRequestBackground` 重試；無自製協定邏輯，
              // 密碼只隨官方 UIA 流程送 homeserver、不落地儲存）。
              onDeleteDevice: (dev) async {
                try {
                  await client.deleteDevice(dev.id);
                  return;
                } on MatrixException catch (e) {
                  if (!e.requireAdditionalAuthentication) {
                    // 其它錯誤（403／網路等）直接回拋，UI 顯示原因。
                    rethrow;
                  }
                }
                final password = await _askPassword(dev.displayName);
                if (password == null) {
                  throw StateError('已取消'); // 文案草案
                }
                await _deleteDeviceWithUia(client, dev.id, password);
              },
              // 批次 III-c：官方 updateDevice PUT 重新命名裝置。
              onRenameDevice: (dev, newName) async {
                await client.updateDevice(dev.id, displayName: newName);
              },
            ),
          ),
        );
    return [
      (
        title: '個人資訊',
        entries: [
          deviceMgmt(),
          _SettingsEntry(
            icon: Icons.key,
            label: '金鑰備份（recovery key）', // 1.5 skeleton；控制項屬加密範疇→待批准
            onTap: () => _open(const KeyBackupRecoveryScreen()),
          ),
          _SettingsEntry(
            icon: Icons.phone_iphone,
            label: '多裝置登入', // 1.13
            onTap: () => _open(const MultiDeviceLoginScreen()),
          ),
          _SettingsEntry(
            icon: Icons.device_hub,
            label: '裝置清單', // 1.5（SDK 官方裝置中繼資料）
            onTap: () => _open(
              DeviceListingScreen(
                // 官方 API：getDevices() 回傳可為 null → 以空清單保底。
                deviceSource: () async =>
                    (await client.getDevices()) ?? <Device>[],
              ),
            ),
          ),
          _SettingsEntry(
            icon: Icons.verified_user,
            label: '裝置驗證', // 1.5 skeleton（加密流程仍 100% 人工審核）
            onTap: () => _open(const DeviceVerificationScreen()),
          ),
        ],
      ),
      (
        title: '一般',
        entries: [
          _SettingsEntry(
            icon: Icons.palette_outlined,
            label: '外觀設定（主題／字型／文字大小／貼圖匯入）', // 批次 C/I；人類注記 Themes+Fonts
            onTap: () => _open(const AppearanceScreen()),
          ),
          _SettingsEntry(
            icon: Icons.search,
            label: '訊息搜尋', // 2.7
            onTap: () => _open(const MessageSearchScreen()),
          ),
          _SettingsEntry(
            icon: Icons.notifications_active,
            label: '推播通知權限', // 1.10 / 2.5（人類注記 Notifications）
            onTap: () => _open(const PushPermissionScreen()),
          ),
          _SettingsEntry(
            icon: Icons.file_download_outlined,
            label: '資料匯出', // 2.9
            onTap: () => _open(const DataExportScreen()),
          ),
          _SettingsEntry(
            icon: Icons.person_off,
            label: '帳號停用', // 2.10
            onTap: () => _open(const AccountDisableScreen()),
          ),
        ],
      ),
      (
        title: 'App info',
        entries: [
          _SettingsEntry(
            icon: Icons.code,
            label: '原始碼（GitHub）', // 人類注記；URL 待 Phase 0 建立後提供
            onTap: null, // 尚未有 repo URL（Phase 0 待辦）→ 暫不可點
          ),
          _SettingsEntry(
            icon: Icons.logout,
            label: '登出',
            onTap: _onLogout,
          ),
        ],
      ),
    ];
  }
}

class _SettingsEntry {
  const _SettingsEntry({
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
}
