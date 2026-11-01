// UI 重構（依人類 LINE_ref 標註，2026-11-01）— 設定頁（底部導航第 3 tab）。
// 骨架：串接既有任務畫面（1.5 裝置清單／1.14 裝置管理／1.13 多裝置／2.7 搜尋／
// 1.10 推播／2.9 匯出／2.10 停用）；本檔不新增功能行為、不觸碰加密邏輯；
// 佔位 carcass 畫面照原樣開啟（行為由各畫面既有注入／預設承擔）。
// 草案，待人類設計定稿。
import 'package:flutter/material.dart';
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
    final entries = _entries();
    return Scaffold(
      appBar: AppBar(title: const Text('設定')), // 文案待人類定稿
      body: ListView(
        children: [
          for (final entry in entries)
            ListTile(
              leading: Icon(entry.icon),
              title: Text(entry.label),
              onTap: entry.onTap,
            ),
        ],
      ),
    );
  }

  List<_SettingsEntry> _entries() {
    final client = widget.client;
    return [
      _SettingsEntry(
        icon: Icons.devices,
        label: '裝置管理', // 1.14（遠端登出裝置）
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
                  ),
              ];
            },
            onDeleteDevice: (dev) async {
              await client.deleteDevice(dev.id);
            },
          ),
        ),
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
            deviceSource: () async => (await client.getDevices()) ?? <Device>[],
          ),
        ),
      ),
      _SettingsEntry(
        icon: Icons.verified_user,
        label: '裝置驗證', // 1.5 skeleton（加密流程仍 100% 人工審核）
        onTap: () => _open(const DeviceVerificationScreen()),
      ),
      _SettingsEntry(
        icon: Icons.key,
        label: '金鑰備份恢復', // 1.5 skeleton
        onTap: () => _open(const KeyBackupRecoveryScreen()),
      ),
      _SettingsEntry(
        icon: Icons.palette_outlined,
        label: '外觀設定', // 批次 C（草案）
        onTap: () => _open(const AppearanceScreen()),
      ),
      _SettingsEntry(
        icon: Icons.search,
        label: '訊息搜尋', // 2.7
        onTap: () => _open(const MessageSearchScreen()),
      ),
      _SettingsEntry(
        icon: Icons.notifications_active,
        label: '推播通知權限', // 1.10 / 2.5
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
      _SettingsEntry(
        icon: Icons.logout,
        label: '登出',
        onTap: _onLogout,
      ),
    ];
  }
}

class _SettingsEntry {
  const _SettingsEntry({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}
