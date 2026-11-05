// 聯絡人 tab widget 測試（UI 重構 2026-11-01：好友／群組兩小節）
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:ring/client_factory.dart';
import 'package:ring/ui/contacts_screen.dart';

void main() {
  testWidgets('聯絡人畫面：空清單顯示「沒有好友／沒有群組」', (tester) async {
    final client = createClient();
    await tester.pumpWidget(
      MaterialApp(
        home: ContactsScreen(
          client: client,
          loadContacts: (_) async => [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('沒有好友'), findsOneWidget);
    expect(find.text('沒有群組'), findsOneWidget);
    expect(find.text('好友（0）'), findsOneWidget);
    expect(find.text('群組（0）'), findsOneWidget);
  });

  testWidgets('direct chat 歸「好友」、普通房歸「群組」，點擊開啟對話', (tester) async {
    final client = createClient();
    // 注入官方 m.direct 帳號資料：SDK `Room.directChatMatrixID` 依此判斷。
    client.accountData['m.direct'] = BasicEvent(
      type: 'm.direct',
      content: {
        '@alice:matrix.org': <String>['!direct:matrix.org'],
      },
    );
    final directRoom = Room(id: '!direct:matrix.org', client: client);
    final groupRoom = Room(id: '!group:matrix.org', client: client);
    // 2026-11-03（title 重構後）：SDK `getLocalizedDisplayname` 對缺
    // 成員 state 的 hero 會走官方 `unsafeGetUserFromMemoryOrFallback` →
    // fire-and-forget `requestUser`（測試環境無 DB → LateError）。注入
    // 真實的 m.room.member state（等同真機 sync 後的狀態）。
    directRoom.setState(StrippedStateEvent(
      type: EventTypes.RoomMember,
      senderId: '@alice:matrix.org',
      stateKey: '@alice:matrix.org',
      content: {'membership': 'join', 'displayname': 'Alice'},
    ));

    Room? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ContactsScreen(
          client: client,
          loadContacts: (_) async => [groupRoom, directRoom],
          openContact: (_, r) => opened = r,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('好友（1）'), findsOneWidget);
    expect(find.text('群組（1）'), findsOneWidget);

    // 先點好友小節內的列表項（direct 在前）。
    await tester.tap(find.byType(ListTile).first);
    await tester.pump();
    expect(opened?.id, '!direct:matrix.org');
  });
}
