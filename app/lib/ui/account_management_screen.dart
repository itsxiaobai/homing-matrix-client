// 第 136 批（人類指示）：管理帳號獨立頁面（從設定 → 一般進入）。
// 只管理**本機**帳號：切換／新增／移除（移除只清本機，不碰伺服器）。
// 回呼由 main.dart → MainShell → RoomsScreen → SettingsBody 傳入。
import 'dart:async';

import 'package:flutter/material.dart';

import '../accounts_store.dart';
import '../l10n/app_strings.dart';
import 'app_icons_generated.dart';

class AccountManagementScreen extends StatefulWidget {
  const AccountManagementScreen({
    super.key,
    required this.onSwitchAccount,
    required this.onAddAccount,
    required this.onRemoveAccount,
  });

  final Future<void> Function(HomingAccount account)? onSwitchAccount;
  final VoidCallback? onAddAccount;
  final Future<void> Function(HomingAccount account)? onRemoveAccount;

  @override
  State<AccountManagementScreen> createState() =>
      _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  List<HomingAccount> _accounts = const [];
  String? _activeId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final accounts = await loadAccounts();
    final active = await loadActiveAccountId();
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      _activeId = active;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.t('管理帳號'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                for (final account in _accounts)
                  ListTile(
                    leading: Icon(AllIcons.personOutline),
                    title: Text(
                      account.userId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      account.homeserver,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (account.id == _activeId) Text(S.t('目前')),
                        IconButton(
                          tooltip: S.t('移除本機帳號'),
                          icon: Icon(AllIcons.deleteOutline),
                          onPressed: widget.onRemoveAccount == null
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: Text(S.t('移除本機帳號？')),
                                      content: Text(S.t(
                                        '只清除本機資料，不會刪除伺服器上的帳號。',
                                      )),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: Text(S.t('取消')),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: Text(S.t('移除')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || !mounted) return;
                                  await widget.onRemoveAccount!(account);
                                  await _load();
                                },
                        ),
                      ],
                    ),
                    onTap: account.id == _activeId ||
                            widget.onSwitchAccount == null
                        ? null
                        : () async {
                            await widget.onSwitchAccount!(account);
                          },
                  ),
                if (widget.onAddAccount != null)
                  ListTile(
                    leading: Icon(AllIcons.personAddOutlined),
                    title: Text(S.t('新增帳號')),
                    onTap: widget.onAddAccount,
                  ),
              ],
            ),
    );
  }
}
