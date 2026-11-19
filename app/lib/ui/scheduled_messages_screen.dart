// 第七十九批（人類指示「製作預約傳送功能」）：跨房間預約管理頁。
// 既有功能在 chat_screen 房間選單可看本房預約；本頁從設定進入，列出所有房。
import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../scheduled_messages.dart';
import 'app_icons_generated.dart';

class ScheduledMessagesScreen extends StatefulWidget {
  const ScheduledMessagesScreen({super.key});

  @override
  State<ScheduledMessagesScreen> createState() =>
      _ScheduledMessagesScreenState();
}

class _ScheduledMessagesScreenState extends State<ScheduledMessagesScreen> {
  List<ScheduledMessage> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final all = await loadScheduledMessages();
    if (!mounted) return;
    setState(() {
      _items = all..sort((a, b) => a.dueAt.compareTo(b.dueAt));
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.t('預約訊息'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(child: Text(S.t('目前沒有預約訊息')))
              : ListView(
                  children: [
                    for (final m in _items)
                      ListTile(
                        leading: Icon(AllIcons.schedule),
                        title: Text(
                          m.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${S.t('房間')}：${m.roomId}\n'
                          '${formatScheduledDue(m.dueAt)}',
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          tooltip: S.t('取消預約'),
                          icon: Icon(AllIcons.close),
                          onPressed: () async {
                            await removeScheduledMessage(m.id);
                            unawaited(_load());
                          },
                        ),
                      ),
                  ],
                ),
    );
  }
}

String formatScheduledDue(int dueAt) {
  final t = DateTime.fromMillisecondsSinceEpoch(dueAt);
  return '${t.year}/${_two(t.month)}/${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';
}

String _two(int n) => n.toString().padLeft(2, '0');
