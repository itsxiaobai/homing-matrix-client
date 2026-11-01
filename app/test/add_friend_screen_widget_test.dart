import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/ui/add_friend_screen.dart';

void main() {
  group('parseMatrixUserId', () {
    test('canonical mxid', () {
      expect(parseMatrixUserId('@alice:matrix.org'), '@alice:matrix.org');
    });

    test('strip matrix.to link', () {
      expect(
        parseMatrixUserId('https://matrix.to/#/@alice:example.net'),
        '@alice:example.net',
      );
    });

    test('reject invalid', () {
      expect(parseMatrixUserId('alice'), isNull);
    });
  });

  testWidgets('invite button reports error on invalid input', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AddFriendScreen(
          homeserver: Uri.parse('https://matrix.org'),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'invalid');
    await tester.tap(find.text('送出邀請'));
    await tester.pumpAndSettle();
    expect(find.textContaining('請輸入有效的 Matrix ID'), findsOneWidget);
  });

  testWidgets('QR scan injects value into textfield', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AddFriendScreen(
          homeserver: Uri.parse('https://matrix.org'),
          scanQr: () async => '@bob:matrix.org',
        ),
      ),
    );
    await tester.tap(find.text('掃碼'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, '@bob:matrix.org');
  });
}
