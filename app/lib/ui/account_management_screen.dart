// 第 138 批（人類定稿）：帳號清單頁——從設定最上方的「使用者身份」列進入。
//
// * 點目前帳號 → 個人資料頁（ProfileScreen）
// * 點其他帳號 → 切換
// * 右上多選 → 勾選後可刪除：只移除該帳號的 device（SDK 官方 deleteDevice），
//   **不呼叫 logout、不登出其他裝置**；本機資料照樣清除。
// * 新增帳號維持在清單尾端。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import '../accounts_store.dart';
import '../l10n/app_strings.dart';
import 'app_icons_generated.dart';
import 'profile_screen.dart';

class AccountManagementScreen extends StatefulWidget {
  const AccountManagementScreen({
    super.key,
    required this.client,
    required this.onSwitchAccount,
    required this.onAddAccount,
    required this.onRemoveAccount,
  });

  final Client client;
  final Future<void> Function(HomingAccount account)? onSwitchAccount;
  final VoidCallback? onAddAccount;
  final AccountRemover? onRemoveAccount;

  @override
  State<AccountManagementScreen> createState() =>
      _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  List<HomingAccount> _accounts = const [];
  String? _activeId;
  bool _loading = true;
  bool _multiSelect = false;
  final Set<String> _selected = <String>{};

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
      _selected.clear();
      _loading = false;
    });
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty || widget.onRemoveAccount == null) return;
    final targets = _accounts
        .where((a) => _selected.contains(a.id))
        .toList(growable: false);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(S.t('刪除帳戶')),
        content: Text(S.t('只移除所选帳號的裝置，不會登出其他裝置；本機資料也會清除。')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(S.t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(S.t('刪除')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var allOk = true;
    for (final a in targets) {
      final ok = await widget.onRemoveAccount!(a, removeDevice: true);
      if (!ok) allOk = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(allOk
            ? S.t('已移除所選裝置與本機帳號')
            : S.t('部分帳號移除裝置失敗；本機資料已清除')),
      ),
    );
    setState(() {
      _multiSelect = false;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_multiSelect
            ? '${S.t('選擇帳號')}（${_selected.length}）'
            : S.t('管理帳號')),
        actions: [
          IconButton(
            tooltip: _multiSelect ? S.t('取消多選') : S.t('多選'),
            icon: Icon(_multiSelect
                ? AllIcons.close
                : AllIcons.checklist),
            onPressed: () => setState(() {
              _multiSelect = !_multiSelect;
              _selected.clear();
            }),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      for (final account in _accounts)
                        ListTile(
                          leading: _multiSelect
                              ? Checkbox(
                                  value: _selected.contains(account.id),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selected.add(account.id);
                                    } else {
                                      _selected.remove(account.id);
                                    }
                                  }),
                                )
                              : Icon(AllIcons.personOutline),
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
                          trailing: _multiSelect
                              ? null
                              : (account.id == _activeId
                                  ? Text(S.t('目前'))
                                  : null),
                          onTap: _multiSelect
                              ? () => setState(() {
                                    if (_selected.contains(account.id)) {
                                      _selected.remove(account.id);
                                    } else {
                                      _selected.add(account.id);
                                    }
                                  })
                              : account.id == _activeId
                                  ? () {
                                      // 目前身份 → 個人資料頁。
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              ProfileScreen(client: widget.client),
                                        ),
                                      );
                                    }
                                  : widget.onSwitchAccount == null
                                      ? null
                                      : () async {
                                          await widget.onSwitchAccount!(account);
                                        },
                        ),
                      if (!_multiSelect && widget.onAddAccount != null)
                        ListTile(
                          leading: Icon(AllIcons.personAddOutlined),
                          title: Text(S.t('新增帳號')),
                          onTap: widget.onAddAccount,
                        ),
                    ],
                  ),
                ),
                if (_multiSelect)
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton(
                        onPressed: _selected.isEmpty ? null : _deleteSelected,
                        child: Text('${S.t('刪除帳戶')}（${_selected.length}）'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
