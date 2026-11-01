// backlog 批次 E（2026-11-01 人類 4 項回饋）：新功能骨架測試（不打網路）。
// * poll_compat（雙前綴相容）：start 事件穩定型別解析、回應掃描
//   （unstable＋stable 皆計；每人取最新一次；忽略結束事件之後的回應）、
//   結束偵測。
// * _ChatPollTile：穩定型別（m.poll.start）投票磚在注入 loader 下可渲染
//   （dual 相容；實際投票／結束送出需實機驗證）。
// * 訊息選取（草案 UI）：長按選單 ＝ 回覆／複製文字／檢舉／分享至外部；
//   注入測試無 event → 無 emoji 反應列；選「回覆」→ 預覽列 → 解除。
// 頭像（getDownloadUri → NetworkImage）與滑動手勢、實際回覆（SDK
// sendTextEvent(inReplyTo:)）需實機驗證；widget test 無平台通道。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// TimelineChunk 官方 SDK 未由 matrix.dart 導出；測試僅用於離線構造 Timeline
// （poll_compat 的掃描層），不改 app 引用路徑。
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:ring/client_factory.dart';
import 'package:ring/poll_compat.dart';
import 'package:ring/ui/chat_screen.dart';
import 'package:ring/ui/image_preview_screen.dart';

Event makeEvent(
  Room room, {
  required String type,
  required Map<String, dynamic> content,
  String eventId = r'$e1',
  required DateTime ts,
  String sender = '@bob:matrix.org',
}) => Event(
  type: type,
  content: content,
  senderId: sender,
  eventId: eventId,
  originServerTs: ts,
  room: room,
);

/// 測試用 Timeline（不做任何網路呼叫）。
Timeline makeTimeline(Room room, List<Event> events) =>
    Timeline(room: room, chunk: TimelineChunk(events: events));

void main() {
  group('poll_compat（雙前綴相容，接收端）', () {
    test('start 事件：穩定型別 m.poll.start 可解析（Element 系相容）', () {
      final client = createClient();
      final room = Room(id: '!room:matrix.org', client: client);
      final base = DateTime(2026, 11, 1, 10);
      final event = makeEvent(
        room,
        type: 'm.poll.start',
        content: {
          'm.poll.start': {
            'kind': PollKind.disclosed.name,
            'max_selections': 1,
            'question': {'org.matrix.msc1767.text': '今天吃什麼？'},
            'answers': [
              {'id': 'a', 'org.matrix.msc1767.text': '便當'},
              {'id': 'b', 'org.matrix.msc1767.text': '麵'},
            ],
          },
        },
        eventId: r'$p',
        ts: base.add(const Duration(minutes: 1)),
      );
      final poll = pollStartContentCompat(event);
      expect(poll, isNotNull);
      expect(poll!.question.mText, '今天吃什麼？');
      expect(poll.answers.map((a) => a.mText), ['便當', '麵']);
      // 非投票事件（例如 m.room.message）→ null（不誤判）。
      final notPoll = makeEvent(
        room,
        type: 'm.room.message',
        content: {'msgtype': 'm.text', 'body': 'hi'},
        eventId: r'$t',
        ts: base.add(const Duration(minutes: 1)),
      );
      expect(pollStartContentCompat(notPoll), isNull);
    });

    test('回應掃描：unstable＋stable 皆計；每人取最新；沒有結束事件照常計', () {
      final client = createClient();
      final room = Room(id: '!room:matrix.org', client: client);
      final base = DateTime(2026, 11, 1, 10);
      // timeline 由新到舊（SDK 實際排序）。
      final timeline = makeTimeline(room, [
        makeEvent(
          room,
          type: 'm.poll.response', // 穩定（Element 系）
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            'm.poll.response': {'answers': ['b']},
          },
          eventId: r'$r-new',
          ts: base.add(const Duration(minutes: 4)),
        ),
        makeEvent(
          room,
          type: PollEventContent.responseType, // unstable（SDK/RING）
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            PollEventContent.responseType: {'answers': ['a']},
          },
          eventId: r'$r-old',
          ts: base.add(const Duration(minutes: 1)),
        ),
        makeEvent(
          room,
          type: PollEventContent.responseType,
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            PollEventContent.responseType: {'answers': ['a']},
          },
          eventId: r'$r-carl',
          ts: base.add(const Duration(minutes: 2)),
          sender: '@carl:matrix.org',
        ),
      ]);
      final votes = pollResponsesCompat(timeline, r'$p');
      expect(votes['@bob:matrix.org'], {'b'}); // 最新一次覆蓋較舊一次。
      expect(votes['@carl:matrix.org'], {'a'});
      expect(pollEndedCompat(timeline, r'$p'), isFalse);
    });

    test('結束偵測與「結束後的回應不計」', () {
      final client = createClient();
      final room = Room(id: '!room:matrix.org', client: client);
      final base = DateTime(2026, 11, 1, 10);
      final timeline = makeTimeline(room, [
        makeEvent(
          room,
          type: PollEventContent.endType,
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            PollEventContent.endType: {},
          },
          eventId: r'$end',
          ts: base.add(const Duration(minutes: 3)),
          sender: '@alice:matrix.org',
        ),
        makeEvent(
          room,
          type: PollEventContent.responseType,
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            PollEventContent.responseType: {'answers': ['late']},
          },
          eventId: r'$r-late',
          ts: base.add(const Duration(minutes: 5)),
        ),
        makeEvent(
          room,
          type: PollEventContent.responseType,
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reference,
              'event_id': r'$p',
            },
            PollEventContent.responseType: {'answers': ['early']},
          },
          eventId: r'$r-early',
          ts: base.add(const Duration(minutes: 1)),
        ),
      ]);
      expect(pollEndedCompat(timeline, r'$p'), isTrue);
      final votes = pollResponsesCompat(timeline, r'$p');
      // 結束後的回應不計（SDK getPollResponses 同規則）。
      expect(votes['@bob:matrix.org'], {'early'});
    });
  });

  group('ChatScreen 訊息選取（草案；注入測試契約：loadMessages 事件為 null）', () {
    testWidgets('長按訊息 → 選單；選「回覆」→ 預覽列；解除', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [
              const ChatMessageView(sender: '@bob:matrix.org', body: '早安'),
            ],
            sendMessage: (_, _) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('早安'));
      await tester.pumpAndSettle();

      expect(find.text('回覆'), findsOneWidget);
      expect(find.text('複製文字'), findsOneWidget);
      expect(find.text('分享至外部'), findsOneWidget);
      expect(find.text('檢舉'), findsOneWidget);
      // 無 event → 無 emoji 反應列（草案預設組 👍…）。
      expect(find.text('👍'), findsNothing);

      await tester.tap(find.text('回覆'));
      await tester.pumpAndSettle();

      // 回覆預覽列出現（輸入列上方）。
      expect(find.text('@bob:matrix.org：早安'), findsOneWidget);
      // 解除回覆。
      await tester.tap(find.byTooltip('解除回覆'));
      await tester.pumpAndSettle();
      expect(find.text('@bob:matrix.org：早安'), findsNothing);
    });

    testWidgets('穩定型別 m.poll.start 的投票磚可渲染（dual 相容）', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [
              ChatMessageView(
                sender: '@bob:matrix.org',
                body: '[投票]', // 文案草案（SDK body 為 Unknown…，不宜露出）
                isPoll: true,
                event: makeEvent(
                  room,
                  type: 'm.poll.start',
                  content: {
                    'm.poll.start': {
                      'kind': PollKind.disclosed.name,
                      'max_selections': 1,
                      'question': {'org.matrix.msc1767.text': '今天吃什麼？'},
                      'answers': [
                        {'id': 'a', 'org.matrix.msc1767.text': '便當'},
                        {'id': 'b', 'org.matrix.msc1767.text': '麵'},
                      ],
                    },
                  },
                  eventId: r'$p',
                  ts: DateTime(2026, 11, 1, 10),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今天吃什麼？'), findsOneWidget);
      expect(find.text('便當'), findsOneWidget);
      expect(find.text('麵'), findsOneWidget);
      // 注入 loader → 無 timeline → 非互動（不顯示投票按鈕）。
      expect(find.byType(TextButton), findsNothing);
    });
  });
}
