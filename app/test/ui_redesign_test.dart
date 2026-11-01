// UI 重構（2026-11-01，依人類 LINE_ref 標註）widget 測試（不打網路）：
// * MainShell 底部 3 tab（聊天／聯絡人／設定）切換
// * 設定頁串接既有任務畫面入口（僅檢查入口存在）
// * 表情面板：開啟＋插入 emoji 到輸入框
// * mic 為 disabled / 輸入文字後送出鈕出現
// * 日期分隔標籤（time_format.dart 純函式）
// * 捲動列表後顯示「滑到底部」鈕
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:ring/client_factory.dart';
import 'package:ring/ui/chat_screen.dart';
import 'package:ring/ui/main_shell.dart';
import 'package:ring/ui/time_format.dart';

void main() {
  group('MainShell', () {
    testWidgets('底部 3 tab 切換（IndexedStack index 變化）', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);
      await tester.pumpWidget(
        MaterialApp(
          home: MainShell(
            client: client,
            loadRooms: (_) async => [room],
            loadContacts: (_) async => [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      IndexedStack stackOf(WidgetTester t) =>
          t.widget<IndexedStack>(find.byType(IndexedStack).first);

      // 預設停在聊天 tab；對話列表列出房間。
      expect(stackOf(tester).index, 0);
      expect(find.text('!room-a:matrix.org'), findsOneWidget);

      // 切到聯絡人（.last → NavigationBar 的目的地，非 AppBar 標題）。
      await tester.tap(find.text('聯絡人').last);
      await tester.pumpAndSettle();
      expect(stackOf(tester).index, 1);
      expect(find.text('沒有好友'), findsOneWidget);

      // 切到設定；設定頁入口列出既有任務畫面。
      await tester.tap(find.text('設定').last);
      await tester.pumpAndSettle();
      expect(stackOf(tester).index, 2);
      expect(find.text('裝置管理'), findsOneWidget);
      expect(find.text('金鑰備份恢復'), findsOneWidget);
      expect(find.text('資料匯出'), findsOneWidget);

      // 設定清單往下捲到底，建構「登出」項（ListView 延遲建構超出視區的項目）。
      // 此時僅設定 tab 的 ListView 處於可見狀態（skipOffstage）→ finder 唯一。
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('登出'), findsOneWidget);

      // 點「登出」→ 確認對話框 → 確認後呼叫注入的 onLogout。
      var logoutCalled = false;
      // 重新掛一個帶 onLogout 注入的殼（避免第一段影響計數）。
      await tester.pumpWidget(
        MaterialApp(
          home: MainShell(
            client: client,
            loadRooms: (_) async => [room],
            loadContacts: (_) async => [],
            onLogout: (c) async {
              logoutCalled = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('設定').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('登出'));
      await tester.pumpAndSettle();
      expect(find.text('確定要登出此裝置？'), findsOneWidget);
      // 對話框裡也有一個「登出」→ 取 overlay 內最後那個（晚於 ListTile）。
      await tester.tap(find.text('登出').last);
      await tester.pumpAndSettle();
      expect(logoutCalled, isTrue);
    });
  });

  group('ChatScreen（UI 重構）', () {
    ChatMessageView msg(String body, DateTime at) => ChatMessageView(
          sender: '@someone:matrix.org',
          body: body,
          sentAt: at,
        );

    testWidgets('mic 為 disabled；輸入文字後送出鈕出現且可按', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);
      final sent = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [],
            sendMessage: (_, text) async => sent.add(text),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 無文字 → mic（disabled）。
      expect(find.byIcon(Icons.send), findsNothing);
      final mic = find.byIcon(Icons.mic_none);
      expect(mic, findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(of: mic, matching: find.byType(IconButton)).first,
            )
            .onPressed,
        isNull,
      );

      // 輸入文字 → 送出鈕出現且啟用。
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      final send = find.byIcon(Icons.send);
      expect(send, findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(of: send, matching: find.byType(IconButton)).first,
            )
            .onPressed,
        isNotNull,
      );

      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, ['hi']);
    });

    testWidgets('表情面板：開啟後插入 emoji 到輸入框', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.byIcon(Icons.emoji_emotions_outlined);
      expect(toggle, findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      // 面板開啟：表情 tab 出現（貼圖 tab 為骨架殼）。
      expect(find.text('表情'), findsOneWidget);
      expect(find.text('貼圖'), findsOneWidget);

      // 插入 emoji：網格第一個（IconButton 的 tooltip／child 文字）。
      await tester.tap(find.text('😀'));
      await tester.pumpAndSettle();
      final tf = tester.widget<TextField>(find.byType(TextField));
      expect(tf.controller!.text, '😀');
    });

    testWidgets('日期分隔：跨日訊息插入「昨天→今天」樣式的分隔標籤', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);

      final now = DateTime.now();
      final twoDaysAgo = now.subtract(const Duration(days: 2));
      final mm = twoDaysAgo.month.toString().padLeft(2, '0');
      final dd = twoDaysAgo.day.toString().padLeft(2, '0');

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async =>
                [msg('舊訊息', twoDaysAgo), msg('新訊息', now)],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今天'), findsOneWidget);
      // twoDaysAgo → 今年其他日 → MM/DD（time_format.dart 純函式）。
      expect(find.text('$mm/$dd'), findsOneWidget);
      expect(daySeparatorLabel(twoDaysAgo), '$mm/$dd');
      expect(daySeparatorLabel(now), '今天');
    });

    testWidgets('捲動列表後出現「滑到底部」鈕', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);
      final now = DateTime.now();

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [
              for (var i = 0; i < 30; i++)
                msg('訊息 $i', now.subtract(Duration(seconds: 30 - i))),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 起始在底部：無按鈕。
      expect(find.byIcon(Icons.arrow_downward), findsNothing);

      // 往下拖曳（視覺捲回舊訊息、離開底部）→ 按鈕出現。
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);

      // 點按鈕 → 回到底部 → 按鈕消失。
      await tester.tap(find.byIcon(Icons.arrow_downward));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.arrow_downward), findsNothing);
    });
  });
}
