// 訊息列計畫（第五十七批・效能）單元測試。
//
// 對應的實作：`app/lib/ui/chat_row_plan.dart`（純函式；不依賴 Flutter Widget）。
// 測試重點：日期分隔 chip 位置、組頭／組尾旗標、自己最後一則（已讀位置）。
import 'package:flutter_test/flutter_test.dart';
import 'package:homing/ui/chat_row_plan.dart';

/// 測試用訊息（只需寄件者與日期）。
class _Msg {
  const _Msg(this.sender, this.day);
  final String sender;
  final String? day;
}

void main() {
  group('buildChatRowPlan（第五十七批）', () {
    test('空清單 → 沒有列', () {
      final plan = buildChatRowPlan(
        messageCount: 0,
        senderOf: (_) => 'x',
        dayLabelOf: (_) => null,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan, isEmpty);
    });

    test('同日同寄件者 → 只有一列訊息（無日期 chip），組頭為 true、組尾為 true', () {
      final msgs = [
        _Msg('a', '11/12'),
        _Msg('a', '11/12'),
      ];
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan.length, 2);
      expect(plan.every((r) => r.kind == ChatRowKind.message), isTrue);
      expect(plan[0].showSender, isTrue, reason: '第一則必為組頭');
      expect(plan[0].showTime, isFalse, reason: '下一則同寄件者 → 非組尾');
      expect(plan[1].showSender, isFalse, reason: '同寄件者連續 → 非組頭');
      expect(plan[1].showTime, isTrue, reason: '最後一則 → 組尾（顯示時間）');
    });

    test('換日 → 在該則之前插入日期分隔 chip', () {
      final msgs = [
        _Msg('a', '11/12'),
        _Msg('a', '11/13'),
      ];
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan.length, 3);
      expect(plan[0].kind, ChatRowKind.message);
      expect(plan[1].kind, ChatRowKind.daySeparator);
      expect(plan[1].label, '11/13');
      expect(plan[2].kind, ChatRowKind.message);
      expect(plan[2].messageIndex, 1);
    });

    test('換寄件者 → 新組頭（顯示頭像＋名字），前一則成為組尾', () {
      final msgs = [
        _Msg('a', '11/12'),
        _Msg('b', '11/12'),
      ];
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan[0].showSender, isTrue);
      expect(plan[0].showTime, isTrue, reason: '下一則換人 → 組尾');
      expect(plan[1].showSender, isTrue, reason: '換寄件者 → 組頭');
      expect(plan[1].showTime, isTrue);
    });

    test('自己最後一則 → isLatestOwn（已讀標記位置）', () {
      final msgs = [
        _Msg('me', '11/12'),
        _Msg('b', '11/12'),
        _Msg('me', '11/12'),
      ];
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: 2,
      );
      expect(plan[0].isLatestOwn, isFalse);
      expect(plan[2].isLatestOwn, isTrue);
      expect(plan[1].isLatestOwn, isFalse);
    });

    test('pending（無日期）→ 不產生日期 chip', () {
      final msgs = [
        _Msg('me', null),
        _Msg('me', '11/12'),
      ];
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan.where((r) => r.kind == ChatRowKind.daySeparator).length, 1);
      expect(plan.first.kind, ChatRowKind.message);
    });

    test('大量訊息（2000 則）→ 計畫列數正確且不拋例外（效能基準）', () {
      final msgs = List<_Msg>.generate(
        2000,
        (i) => _Msg(i % 3 == 0 ? 'a' : 'b', '11/12'),
      );
      final plan = buildChatRowPlan(
        messageCount: msgs.length,
        senderOf: (i) => msgs[i].sender,
        dayLabelOf: (i) => msgs[i].day,
        myId: 'me',
        latestOwnIndex: -1,
      );
      expect(plan.length, 2000);
      expect(plan.every((r) => r.kind == ChatRowKind.message), isTrue);
    });
  });
}
