// UI 重構（2026-11-01，依人類 LINE_ref 標註）widget 測試（不打網路）：
// * MainShell 底部 4 tab（聊天／聯絡人／通話／設定）切換 — 批次 G 改膠囊列
//   （Element X 式、icon-only）→ 以 tooltip 定位分頁鈕（非可見文字）。
// * 設定頁串接既有任務畫面入口（僅檢查入口存在）
// * 表情面板：開啟＋插入 emoji 到輸入框
// * mic 為 disabled / 輸入文字後送出鈕出現
// * 日期分隔標籤（time_format.dart 純函式）
// * 捲動列表後顯示「滑到底部」鈕
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:ring/client_factory.dart';
import 'package:ring/main.dart' show RingApp, ringFontFamily, ringTextScale, ringTheme, ringThemeMode, ringUseDynamicColor;
import 'package:ring/ui/chat_screen.dart';
import 'package:ring/ui/main_shell.dart';
import 'package:ring/ui/time_format.dart';

class _FakeSpaceRoom extends Room {
  _FakeSpaceRoom({required super.client, required super.id});
  @override
  bool get isSpace => true;
}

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

      // 批次 H（人類實機回饋）：膠囊可見＋文字標籤有畫出來。
      // （『聊天』在膠囊與 Rooms AppBar 各一 → 不作唯一性斷言。）
      expect(find.text('聯絡人'), findsOneWidget);
      expect(find.text('通話'), findsOneWidget); // _CallsTab 關閉狀態（offstage）不計
      expect(find.text('設定'), findsOneWidget);

      // 切到聯絡人（byTooltip → 膠囊列 IconButton 而非 AppBar 標題）。
      await tester.tap(find.byTooltip('聯絡人'));
      await tester.pumpAndSettle();
      expect(stackOf(tester).index, 1);
      expect(find.text('沒有好友'), findsOneWidget);

      // 批次 G：通話 tab（index 2）為空骨架。
      await tester.tap(find.byTooltip('通話'));
      await tester.pumpAndSettle();
      expect(stackOf(tester).index, 2);
      expect(find.text('尚無通話紀錄'), findsOneWidget);

      // 切到設定（批次 G：4 tab → index 3）。
      await tester.tap(find.byTooltip('設定'));
      await tester.pumpAndSettle();
      expect(stackOf(tester).index, 3);
      expect(find.text('裝置管理'), findsOneWidget);
      // 批次 III-b：設定頁依人類注記參考圖重分區（Profile／個人資訊／一般／App info）；
      // 「金鑰備份恢復」→「金鑰備份（recovery key）」（recovery key 控制屬加密範疇，UI 骨架不變）。
      expect(find.text('金鑰備份（recovery key）'), findsOneWidget);
      // 批次 III-b：Profile 區佔首屏，「一般」區（資料匯出）須捲動後才建構。
      expect(find.text('資料匯出'), findsNothing);

      // 設定清單往下捲到底，建構「登出」項（ListView 延遲建構超出視區的項目）。
      // 此時僅設定 tab 的 ListView 處於可見狀態（skipOffstage）→ finder 唯一。
      // （2026-11-03：Suggestion #2「進階」分區使清單更長 → 迴圈捲至出現為止。）
      for (var i = 0; i < 8 && find.text('登出').evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      expect(find.text('登出'), findsOneWidget);
      expect(find.text('資料匯出'), findsOneWidget);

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
      await tester.tap(find.byTooltip('設定'));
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

    testWidgets('批次 G：頂列「＋」→ 三項合一 sheet（建立／加入公開／好友QR）', (tester) async {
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

      await tester.tap(find.byTooltip('新增'));
      await tester.pumpAndSettle();
      expect(find.text('建立聊天室'), findsOneWidget);
      expect(find.text('加入公開聊天室'), findsOneWidget);
      expect(find.text('加入好友（Matrix ID／QR）'), findsOneWidget);

      // 點 sheet 外（modal barrier）→ 關閉，不觸發任何方法（不打網路）。
      await tester.tapAt(const Offset(400, 80));
      await tester.pumpAndSettle();
      expect(find.text('建立聊天室'), findsNothing);
    });

    testWidgets('批次 I③：Spaces 預設收合（點標題展開）', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);
      final space = _FakeSpaceRoom(client: client, id: '!space-a:matrix.org');
      await tester.pumpWidget(
        MaterialApp(
          home: MainShell(
            client: client,
            loadRooms: (_) async => [room, space],
            loadContacts: (_) async => [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 預設收合：只見 Spaces 標題，不見 space 房間。
      expect(find.text('Spaces（1）'), findsOneWidget);
      expect(find.text('!space-a:matrix.org'), findsNothing);

      await tester.tap(find.text('Spaces（1）'));
      await tester.pumpAndSettle();
      expect(find.text('!space-a:matrix.org'), findsOneWidget);
    });
  });

  group('RingApp 外觀執行緒（批次 H）', () {
    test('ringTheme 純函式：fontFamily 有帶入 ThemeData', () {
      final withFont = ringTheme(
        Brightness.light,
        seedColor: const Color(0xFFFFBD9F),
        fontFamily: 'ringCustom',
      );
      // 本 Flutter 版本的 ThemeData 無 fontFamily getter（僅建構參數，
      // 套用進 textTheme）→ 由 textTheme 讀回驗證。
      expect(withFont.textTheme.bodyLarge!.fontFamily, 'ringCustom');
      final defaultFont = ringTheme(
        Brightness.light,
        seedColor: const Color(0xFFFFBD9F),
      );
      expect(defaultFont.textTheme.bodyLarge!.fontFamily, isNot('ringCustom'));
    });

    testWidgets('外觀 notifier 變動 → MaterialApp 主題即時重建', (tester) async {
      addTearDown(() {
        ringFontFamily.value = null;
        ringUseDynamicColor.value = false;
      });
      ringFontFamily.value = null;
      ringUseDynamicColor.value = false;

      await tester.pumpWidget(RingApp(vodozemacReady: true, seedColorHex: null));
      await tester.pump();

      ThemeData themeOf() => Theme.of(tester.element(find.byType(Navigator).first));
      String? fontFamilyOf() => themeOf().textTheme.bodyLarge!.fontFamily;
      expect(fontFamilyOf(), isNot('ringCustom'));

      // 字型即時生效（人類批准「導入即生效」）。
      // 注意：MaterialApp 內建 AnimatedTheme 有 200ms 過渡 → 需 settle 到底。
      ringFontFamily.value = 'ringCustom';
      await tester.pumpAndSettle();
      expect(fontFamilyOf(), 'ringCustom');

      // 動態取色開關：測試環境無平台桌布色 → 維持種子色分支（真機動態色
      // 效果屬實機驗證）。
      ringUseDynamicColor.value = true;
      await tester.pumpAndSettle();
      expect(fontFamilyOf(), 'ringCustom'); // 不重置字型
    });
    testWidgets('批次 I①：文字大小與深淺模式 notifier 即時更新', (tester) async {
      addTearDown(() {
        ringTextScale.value = 1.0;
        ringThemeMode.value = ThemeMode.system;
      });
      ringTextScale.value = 1.0;
      ringThemeMode.value = ThemeMode.system;
      await tester.pumpWidget(RingApp(vodozemacReady: true, seedColorHex: null));
      await tester.pumpAndSettle();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
      expect(app.themeMode, ThemeMode.system);
      final mq = MediaQuery.of(tester.element(find.byType(Navigator).first));
      expect(mq.textScaler.scale(10), closeTo(10.0, 0.001));

      ringTextScale.value = 1.3;
      ringThemeMode.value = ThemeMode.dark;
      await tester.pumpAndSettle();
      final app2 = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
      expect(app2.themeMode, ThemeMode.dark);
      final mq2 = MediaQuery.of(tester.element(find.byType(Navigator).first));
      expect(mq2.textScaler.scale(10), closeTo(13.0, 0.001));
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

    testWidgets('批次 G：輸入列單一「＋」→ 選單三項（相機／照片／檔案）', (tester) async {
      final client = createClient();
      final room = Room(id: '!room-a:matrix.org', client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            room: room,
            loadMessages: (_) async => [],
            sendMessage: (_, _) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 批次 III-c：展開式附件面板——閉合時僅「＋」；展開後顯示相機／相簿（輸入列）
      // 與下方 Files／聯絡／位置 option row（草案）。
      expect(find.byTooltip('新增附件'), findsOneWidget);
      expect(find.byTooltip('相機'), findsNothing);
      expect(find.byTooltip('相簿'), findsNothing);
      expect(find.text('檔案'), findsNothing);

      await tester.tap(find.byTooltip('新增附件'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('相機'), findsOneWidget);
      expect(find.byTooltip('相簿'), findsOneWidget);
      expect(find.text('檔案'), findsOneWidget);

      // 不實際點選項（file picker／相機權限屬裝置行為）；點「×」收起面板。
      await tester.tap(find.byTooltip('關閉附件面板'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('相機'), findsNothing);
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

      // 2026-11-03 重構：ListView(reverse: true)（官方聊天室標準做法，
      // offset 0＝最新）——視覺上「下拉看舊訊息」＝ Offset(0, 200)
      //（reverse 軸向：offset 離 0 越遠＝越舊）。
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);

      // 點按鈕 → 回到底部（offset 0）→ 按鈕消失。
      await tester.tap(find.byIcon(Icons.arrow_downward));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.arrow_downward), findsNothing);
    });
  });
}
