// 第 136 批：預約訊息背景設定（電源／網路）從聊天室 ⋮ 移到設定 → 一般。
// 共用 sheet，聊天室不再持有此入口；邏輯與原本完全相同（只呼叫官方／平台 API）。
import 'package:flutter/material.dart';

import '../background_readiness.dart';
import '../l10n/app_strings.dart';
import 'app_icons_generated.dart';

Future<void> showScheduledBackgroundSettings(BuildContext context) async {
  final ignoring = await isIgnoringBatteryOptimizations();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              S.t('預約訊息背景設定'),
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: Icon(ignoring
                ? AllIcons.check
                : AllIcons.warningAmberRounded),
            title: Text(S.t('電源使用限制')),
            subtitle: Text(ignoring
                ? S.t('已忽略電池最佳化（可背景準點送）')
                : S.t('尚未忽略；點此請求關閉')),
            onTap: () async {
              final navigator = Navigator.of(ctx);
              await requestIgnoreBatteryOptimizations();
              navigator.pop();
            },
          ),
          ListTile(
            leading: Icon(AllIcons.cloudOutlined),
            title: Text(S.t('網路')),
            subtitle: Text(S.t('沒網路時保留預約，連上才送；點此開網路設定')),
            onTap: () async {
              final navigator = Navigator.of(ctx);
              await openNetworkSettings();
              navigator.pop();
            },
          ),
        ],
      ),
    ),
  );
}
