// 第四十六批（人類回報「群組公告還是被當成緊急訊息，應該恢復成一般公告」）
// —— 公告橫幅元件（首頁公告列與聊天室內釘選橫幅**共用同一元件**）。
//
// ## 分流原則（第四十二批確立、第四十六批落實）
//
// | 類型       | 資料來源            | 樣式                  | 前綴   |
// |------------|---------------------|-----------------------|--------|
// | 一般公告   | 聊天室**釘選**訊息  | 中性色＋廣播 icon     | 公告： |
// | 緊急示警   | PWS RSS **官方 feed** | LINE 緊急紅卡片       | （無） |
//
// 兩者資料來源與語意都不同（被動的聊天室公告 vs 官方災害示警），不可混用。
// 因此本元件**只**服務「一般公告」，且**不使用**緊急紅。
//
// 第 136 批（人類提供 LINE 截圖定稿）：改為卡片式＋折疊箭頭，
// 展開後提供「不要再顯示」（持久化）與「最小化」（本次行程）。
// 取消釘選圖示由呼叫端傳入（`CompoundPinOffIcon`，圖釘＋斜槓）。
import 'dart:async';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../l10n/app_strings.dart';
import 'compound_icon.dart';
import 'design_tokens.dart';

/// 一般公告橫幅（中性色；非緊急紅）。
class AnnouncementBanner extends StatefulWidget {
  const AnnouncementBanner({
    super.key,
    required this.text,
    this.title,
    this.onTap,
    this.trailing,
    this.dense = false,
    this.eventId,
  });

  /// 公告內容（已去除前綴；本元件自行加上「公告：」）。
  final String text;

  /// 副標（來源聊天室名稱／時間等）；null 則不顯示副標。
  final String? title;

  /// 點擊動作（跳到訊息／開啟聊天室）；null 則不可點。
  final VoidCallback? onTap;

  /// 右側尾端元件（例如「取消釘選」鈕）。
  final Widget? trailing;

  /// 緊湊模式（聊天室內橫幅用；首頁公告列用預設）。
  final bool dense;

  /// 「不要再顯示」的持久化 key（events id）；null 表示不記憶。
  final String? eventId;

  @override
  State<AnnouncementBanner> createState() => _AnnouncementBannerState();
}

class _AnnouncementBannerState extends State<AnnouncementBanner> {
  bool _expanded = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    if (widget.eventId != null) unawaited(_loadHidden());
  }

  Future<void> _loadHidden() async {
    try {
      final raw = await AppSettings.get(
        'hidden_announcement_${widget.eventId}',
      );
      if (!mounted) return;
      if (raw == '1') setState(() => _hidden = true);
    } on Object {
      // 讀取失敗時照常顯示。
    }
  }

  Future<void> _hideForever() async {
    if (widget.eventId != null) {
      await AppSettings.set('hidden_announcement_${widget.eventId}', '1');
    }
    if (mounted) setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            dense: widget.dense,
            leading: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: CompoundIcon(
                CompoundIcons.check,
                size: 18,
                color: scheme.onPrimary,
              ),
            ),
            title: Text(
              '公告：${widget.text}',
              maxLines: _expanded ? null : 2,
              overflow: _expanded ? null : TextOverflow.ellipsis,
            ),
            subtitle: (widget.title == null || widget.title!.isEmpty)
                ? null
                : Text(
                    widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: kTextSecondary),
                  ),
            onTap: widget.onTap,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: _expanded ? S.t('最小化') : S.t('展開公告'),
                  icon: CompoundIcon(
                    _expanded
                        ? CompoundIcons.chevronUp
                        : CompoundIcons.chevronDown,
                    size: 22,
                    color: scheme.onSurface,
                  ),
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => unawaited(_hideForever()),
                    child: Text(S.t('不要再顯示')),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _expanded = false),
                    child: Text(S.t('最小化')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
