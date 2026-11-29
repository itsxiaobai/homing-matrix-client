// 第 134 批：聊天列表 golden test + 無限高回歸防護。
//
// 緣起（2026-11-28 實機）：回覆引言卡片用 `Row(crossAxisAlignment: stretch)`，
// 在 ListView child 的無限高約束下會讓該列無限高 → `maxScrollExtent=Infinity`
// → 畫面只剩最新兩列、其下全黑。此檔用 golden 固定聊天列版位，並直接用
// 斷言守住「maxScrollExtent 必須有限」，避免同一個 bug 再發生。
//
// 注入 `loadMessages`（不打網路、不碰 SDK timeline），故可穩定重現。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:homing/client_factory.dart';
import 'package:homing/ui/chat_screen.dart';

const Size _kSurface = Size(420, 700);

Widget _screen() {
  final client = createClient();
  final room = Room(id: '!room-golden:matrix.org', client: client);
  return MaterialApp(
    home: ChatScreen(
      room: room,
      loadMessages: (_) async => const [
        ChatMessageView(sender: '@alice:matrix.org', body: 'hello'),
        ChatMessageView(
          sender: '@bob:matrix.org',
          body: 'quoted reply',
          replyToSender: '@alice:matrix.org',
          replyToBody: 'hello',
        ),
        ChatMessageView(
          sender: '@alice:matrix.org',
          body: 'last one',
          isEdited: true,
        ),
      ],
    ),
  );
}

Future<void> _pumpScreen(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(_kSurface);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_screen());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('聊天列表 golden（含回覆引言／已編輯記號）', (tester) async {
    await _pumpScreen(tester);

    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('goldens/chat_list.png'),
    );
  });

  testWidgets('聊天列表 maxScrollExtent 必為有限值', (tester) async {
    await _pumpScreen(tester);

    final listScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final state = tester.state<ScrollableState>(listScrollable);
    expect(state.position.maxScrollExtent.isFinite, isTrue);
  });
}
