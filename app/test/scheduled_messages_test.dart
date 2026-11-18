// 第六十九批（F-2/P1 預約訊息）：純邏輯單元測試（不碰 sqflite／Timer）。
import 'package:flutter_test/flutter_test.dart';
import 'package:homing/scheduled_messages.dart';

void main() {
  group('預約訊息（第六十九批）', () {
    test('解析空值／壞格式 → 空清單', () {
      expect(parseScheduledMessages(null), isEmpty);
      expect(parseScheduledMessages('not json'), isEmpty);
      expect(parseScheduledMessages('{}'), isEmpty);
      expect(parseScheduledMessages('[1, "x", null]'), isEmpty);
    });

    test('序列化 → 解析 還原欄位', () {
      final messages = [
        ScheduledMessage(
          id: 'a',
          roomId: '!r:example.org',
          text: '記得繳費',
          dueAt: 1800000000000,
        ),
      ];
      final decoded = parseScheduledMessages(encodeScheduledMessages(messages));
      expect(decoded.length, 1);
      expect(decoded.first.id, 'a');
      expect(decoded.first.roomId, '!r:example.org');
      expect(decoded.first.text, '記得繳費');
      expect(decoded.first.dueAt, 1800000000000);
    });

    test('缺欄位／空欄位的項目被略過', () {
      final raw = '[{"id":"ok","roomId":"!r","text":"hi","dueAt":5},'
          '{"id":"","roomId":"!r","text":"hi","dueAt":5},'
          '{"id":"bad","roomId":"!r","dueAt":5}]';
      expect(parseScheduledMessages(raw).length, 1);
    });

    test('到期筛选：dueAt <= now', () {
      final messages = [
        ScheduledMessage(id: 'a', roomId: '!r', text: '過去', dueAt: 100),
        ScheduledMessage(id: 'b', roomId: '!r', text: '現在', dueAt: 200),
        ScheduledMessage(id: 'c', roomId: '!r', text: '未來', dueAt: 300),
      ];
      final due = dueScheduledMessages(messages, 200);
      expect(due.map((m) => m.id), ['a', 'b']);
      expect(dueScheduledMessages(messages, 50), isEmpty);
    });
  });
}
