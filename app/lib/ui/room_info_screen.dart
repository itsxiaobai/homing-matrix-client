// 批次十二③（人類指示「all」＋new_ref/room info 結構參考）：
// 聊天室資訊頁骨架。全部使用 SDK 官方 API：
//   靜音＝`Room.pushRuleState`／`setPushRuleState`（room.dart L2488/L2534，
//     rooms_screen L1110 同一用法：state != notify 即視為已靜音）
//   成員＝既有 GroupMemberManageScreen（官方 getParticipants／invite／kick）
//   邀請＝`Room.invite(id)`（room.dart L1574）
//   離開＝官方 `Room.leave()`＋`Room.forget()`（rooms_screen _deleteRoom 同路徑）
//   「公告房間」＝本機旗標（AppSettings.announcement_rooms；⑤首頁緊急訊息橫幅
//     的觸發來源，Phase 4 草案——待人類定稿；不影響伺服器狀態）。
// 封鎖／檢舉／非好友過濾＝既有畫面（block_user_screen／report_user_screen／
// message_filter），本頁不重複（上輪分析更正）。骨架草案，待人類設計定稿。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import '../app_settings.dart';
import 'group_chat_manage_screen.dart';

class RoomInfoScreen extends StatefulWidget {
  const RoomInfoScreen({super.key, required this.room});

  final Room room;

  @override
  State<RoomInfoScreen> createState() => _RoomInfoScreenState();
}

class _RoomInfoScreenState extends State<RoomInfoScreen> {
  bool _announce = false;
  bool _muted = false;
  int _memberCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? name;
    try {
      name = widget.room.getLocalizedDisplayname();
      if (name == 'Empty chat') {
        name = null;
      }
    } catch (_) {}
    var announce = false;
    try {
      announce = await AppSettings.announcementRooms().then(
        (s) => s.contains(widget.room.id),
      );
    } catch (_) {
      // 測試環境／無 sqflite → 預設非公告房間。
    }
    var muted = false;
    try {
      muted = widget.room.pushRuleState != PushRuleState.notify;
    } catch (_) {}
    var members = 0;
    try {
      members = widget.room.getParticipants().length;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _announce = announce;
      _muted = muted;
      _memberCount = members;
    });
  }

  /// ⑤（草案）：本機公告房間旗標——開啟後該房間的最新官方釘選訊息會出現在
  /// 首頁橫幅。僅本機設定，不送伺服器。
  Future<void> _setAnnounce(bool value) async {
    await AppSettings.setAnnouncementRoom(widget.room.id, value);
    if (mounted) {
      setState(() => _announce = value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(value
              ? '已設為公告房間（首頁將顯示其緊急訊息）' // 草案文案
              : '已取消公告房間'), // 草案文案
        ),
      );
    }
  }

  /// 靜音＝官方 push rule（rooms_screen 同款判斷）。
  Future<void> _setMuted(bool value) async {
    try {
      await widget.room.setPushRuleState(
        value ? PushRuleState.dontNotify : PushRuleState.notify,
      );
      if (mounted) setState(() => _muted = value);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('設定失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 邀請＝官方 `Room.invite`。v0：與既有成員管理共用成功／失敗訊息樣式。
  Future<void> _invite() async {
    final controller = TextEditingController();
    final mxid = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('邀請成員'), // 文案草案
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Matrix ID（例如 @user:server）', // 文案草案
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('邀請'),
          ),
        ],
      ),
    );
    if (mxid == null || mxid.isEmpty) return;
    try {
      await widget.room.invite(mxid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已邀請 $mxid')), // 文案草案
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('邀請失敗：$e')), // 文案草案
        );
      }
    }
  }

  /// 離開＋刪除對話＝官方 leave＋forget（rooms_screen._deleteRoom 同確認文案）。
  Future<void> _leave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出聊天室？'), // 文案草案
        content: const Text(
          '這會退出聊天室並讓本裝置不再顯示該對話（伺服器端）。\n此操作無法在本裝置復原。',
        ), // 文案草案
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.room.leave();
      try {
        await widget.room.forget();
      } catch (_) {
        // forget 失敗（例如需先完成 leave 同步）→ 以房間清單過濾為準。
      }
      // 已退出 → 資訊頁／聊天室都不再有內容，回導覽根（骨架行為）。
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('退出失敗：$e')), // 文案草案
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String title = widget.room.id;
    try {
      final name = widget.room.getLocalizedDisplayname();
      if (name.isNotEmpty && name != 'Empty chat') {
        title = name;
      }
    } catch (_) {}
    String? topic;
    try {
      topic = (widget.room.topic.isNotEmpty && widget.room.topic != '')
          ? widget.room.topic
          : null;
    } catch (_) {}
    return Scaffold(
      appBar: AppBar(title: Text(title)), // 文案／視覺待 UI 定稿
      body: ListView(
        children: [
          // 標頭：名稱＋ID＋成員數＋topic（骨架，零樣式）。
          ListTile(
            leading: const Icon(Icons.chat_bubble_outline),
            title: Text(title),
            subtitle: Text(
              [
                widget.room.id,
                if (_memberCount > 0) '成員 $_memberCount', // 文案草案
              ].join('\n'),
            ),
          ),
          if (topic != null)
            ListTile(
              leading: const Icon(Icons.notes),
              title: const Text('說明'), // 文案草案
              subtitle: Text(topic),
            ),
          const Divider(),
          // ⑤（Phase 4 草案）：公告房間旗標。
          SwitchListTile(
            title: const Text('公告房間'), // 文案草案
            subtitle: const Text('開啟＝此房間的最新釘選訊息將顯示在首頁緊急訊息列（本機設定草案）'),
            value: _announce,
            onChanged: (v) => _setAnnounce(v),
          ),
          SwitchListTile(
            title: const Text('靜音'), // 2.5
            subtitle: const Text('官方通知規則（伺服器端）'), // 文案草案
            value: _muted,
            onChanged: (v) => _setMuted(v),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.group_outlined),
            title: const Text('成員管理'), // 2.2（既有骨架畫面）
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupMemberManageScreen(
                    loadMembers: () async {
                      final participants = widget.room.getParticipants();
                      return [
                        for (final p in participants) p.id,
                      ];
                    },
                    inviteMember: (mxid) => widget.room.invite(mxid),
                    kickMember: (mxid) => widget.room.kick(mxid),
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.person_add_outlined),
            title: const Text('邀請成員'), // 文案草案
            onTap: _invite,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('退出聊天室'), // 文案草案
            onTap: _leave,
          ),
        ],
      ),
    );
  }
}
