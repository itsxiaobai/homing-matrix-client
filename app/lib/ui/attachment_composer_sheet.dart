// 第 142 批（人類指示）：統一的附件輸入面板。
//
// 不沿用 Material 3 的 showModalBottomSheet／ListTile／FilledButton 版位：
// 用自訂 Stack＋GestureDetector＋Container 疊出 LINE 式輸入面板，配色／間距
// 走 Homing 既有 token（不引入新依賴、不抄任何品牌素材）。
//
// 三個入口（檔案／相簿／相機）都改成：選完先停在這裡，縮圖＋文字一起
// 編輯，再選「送出」或「預約送出」。
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'app_icons_generated.dart';

/// 一筆待送附件（bytes 已讀入，便於縮圖與送出／預約共用）。
class AttachmentDraft {
  const AttachmentDraft({
    required this.bytes,
    required this.name,
    this.path,
    this.isImage = true,
  });

  final Uint8List bytes;
  final String name;
  final String? path;
  final bool isImage;
}

enum AttachmentComposerAction { cancel, send, schedule }

class AttachmentComposerResult {
  const AttachmentComposerResult(
    this.action,
    this.text,
    this.keepOriginal,
    this.dueAt,
    this.items,
  );

  final AttachmentComposerAction action;
  final String text;
  final bool keepOriginal;
  final DateTime? dueAt;

  /// 使用者移除過後仍保留的附件（顺序不变）。
  final List<AttachmentDraft> items;
}

/// 顯示自訂附件 composer；取消回 null。
Future<AttachmentComposerResult?> showAttachmentComposer(
  BuildContext context, {
  required List<AttachmentDraft> initial,
  bool allowQualityToggle = false,
}) {
  final items = List<AttachmentDraft>.from(initial);
  final controller = TextEditingController();
  return Navigator.of(context).push<AttachmentComposerResult>(
    PageRouteBuilder<AttachmentComposerResult>(
      opaque: false,
      barrierDismissible: false,
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, animation, secondaryAnimation) => _AttachmentComposer(
        items: items,
        controller: controller,
        allowQualityToggle: allowQualityToggle,
      ),
    ),
  );
}

class _AttachmentComposer extends StatefulWidget {
  const _AttachmentComposer({
    required this.items,
    required this.controller,
    required this.allowQualityToggle,
  });

  final List<AttachmentDraft> items;
  final TextEditingController controller;
  final bool allowQualityToggle;

  @override
  State<_AttachmentComposer> createState() => _AttachmentComposerState();
}

class _AttachmentComposerState extends State<_AttachmentComposer> {
  bool _keepOriginal = true;
  DateTime? _due;

  void _close(AttachmentComposerAction action) {
    final text = widget.controller.text.trim();
    Navigator.of(context).pop(
      AttachmentComposerResult(
        action,
        text,
        _keepOriginal,
        _due,
        List<AttachmentDraft>.from(widget.items),
      ),
    );
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final initial = now.add(const Duration(minutes: 5));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() => _due = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // 背景輕觸取消（自訂，不依赖 Material barrier dismiss）。
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _close(AttachmentComposerAction.cancel),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                onTap: () {}, // 吃掉面板內的 tap，避免穿透取消。
                child: AnimatedPadding(
                  duration: const Duration(milliseconds: 150),
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 拖曳指示條（自訂）。
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: scheme.outline,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(S.t('附件'), style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          )),
                          const SizedBox(height: 10),
                          if (widget.items.isNotEmpty)
                            SizedBox(
                              height: 84,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: widget.items.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (_, i) {
                                  final item = widget.items[i];
                                  return Stack(
                                    children: [
                                      Container(
                                        width: 84,
                                        height: 84,
                                        clipBehavior: Clip.antiAlias,
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerLowest,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: item.isImage
                                            ? Image.memory(
                                                item.bytes,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) =>
                                                    Icon(AllIcons.image,
                                                        color: scheme.onSurfaceVariant),
                                              )
                                            : Center(
                                                child: Icon(AllIcons.insertDriveFileOutlined,
                                                    color: scheme.onSurfaceVariant),
                                              ),
                                      ),
                                      Positioned(
                                        right: 0,
                                        top: 0,
                                        child: GestureDetector(
                                          onTap: () =>
                                              setState(() => widget.items.removeAt(i)),
                                          child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              color: scheme.surface,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(AllIcons.close,
                                                size: 16, color: scheme.onSurface),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          const SizedBox(height: 10),
                          // 文字輸入（自訂容器＋无边框輸入框）。
                          Container(
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: TextField(
                              controller: widget.controller,
                              maxLines: 3,
                              decoration: InputDecoration(
                                hintText: S.t('訊息內容（選填）'),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (widget.allowQualityToggle)
                            GestureDetector(
                              onTap: () => setState(
                                () => _keepOriginal = !_keepOriginal,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    Icon(
                                      _keepOriginal
                                          ? AllIcons.check
                                          : AllIcons.close,
                                      size: 18,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      S.t('原始畫質'),
                                      style: TextStyle(color: scheme.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: _pickDue,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Icon(AllIcons.schedule,
                                      size: 18, color: scheme.onSurfaceVariant),
                                  const SizedBox(width: 8),
                                  Text(
                                    _due == null
                                        ? S.t('選擇送出時間')
                                        : _formatDue(_due!),
                                    style: TextStyle(color: scheme.onSurface),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              _Pill(
                                label: S.t('取消'),
                                primary: false,
                                onTap: () =>
                                    _close(AttachmentComposerAction.cancel),
                              ),
                              const SizedBox(width: 8),
                              _Pill(
                                label: S.t('預約送出'),
                                primary: false,
                                onTap: _due == null || widget.items.isEmpty
                                    ? null
                                    : () => _close(
                                        AttachmentComposerAction.schedule),
                              ),
                              const SizedBox(width: 8),
                              _Pill(
                                label: S.t('送出'),
                                primary: true,
                                onTap: widget.items.isEmpty
                                    ? null
                                    : () => _close(AttachmentComposerAction.send),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onTap == null
                ? scheme.surfaceContainerLowest
                : (primary ? scheme.primary : scheme.surface),
            borderRadius: BorderRadius.circular(12),
            border: primary ? null : Border.all(color: scheme.outline),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: onTap == null
                  ? scheme.onSurfaceVariant
                  : (primary ? scheme.onPrimary : scheme.onSurface),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDue(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/'
    '${d.day.toString().padLeft(2, '0')} '
    '${d.hour.toString().padLeft(2, '0')}:'
    '${d.minute.toString().padLeft(2, '0')}';
