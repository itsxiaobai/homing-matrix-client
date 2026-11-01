import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/client_factory.dart';
import 'package:ring/ui/add_friend_screen.dart';
import 'package:ring/ui/block_user_screen.dart';
import 'package:ring/ui/contacts_screen.dart';
import 'package:ring/ui/device_verification_screen.dart';
import 'package:ring/ui/key_backup_recovery_screen.dart';
import 'package:ring/ui/new_device_setup_screen.dart';
import 'package:ring/ui/report_user_screen.dart';

void main() {
  testWidgets('contacts screen renders', (tester) async {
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
    // UI 重構（2026-11-01）：好友／群組兩小節的空清單文案。
    expect(find.text('沒有好友'), findsOneWidget);
    expect(find.text('沒有群組'), findsOneWidget);
  });

  testWidgets('add friend validation', (tester) async {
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

  testWidgets('block user empties list smoke', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlockUserScreen(
          block: (_) async {},
          listBlocked: () async => [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('封鎖使用者'), findsOneWidget);
  });

  testWidgets('report user submission', (tester) async {
    final reports = <List<String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ReportUserScreen(
          report: (target, reason) async => reports.add([target, reason]),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '@bad:matrix.org');
    await tester.enterText(find.byType(TextField).last, 'scam');
    await tester.tap(find.text('送出檢舉'));
    await tester.pumpAndSettle();
    expect(reports, hasLength(1));
  });

  testWidgets('device verification flows call inject', (tester) async {
    var called = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceVerificationScreen(
          bootstrapAction: () async => called++,
          verificationRequestAction: () async => called++,
        ),
      ),
    );
    await tester.tap(find.text('Bootstrap cross-signing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('開始 QR/Emoji 驗證'));
    await tester.pumpAndSettle();
    expect(called, 2);
  });

  testWidgets('key backup submit', (tester) async {
    final values = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: KeyBackupRecoveryScreen(onRecover: (k) async => values.add(k)),
      ),
    );
    await tester.enterText(find.byType(TextField), 'key');
    await tester.tap(find.text('恢復金鑰'));
    await tester.pumpAndSettle();
    expect(values, ['key']);
  });

  testWidgets('new device setup runs path A', (tester) async {
    var triggered = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NewDeviceSetupScreen(onHasRecoveryKey: () async => triggered = true),
      ),
    );
    await tester.tap(find.text('方式 A：輸入 recovery key'));
    await tester.pumpAndSettle();
    expect(triggered, isTrue);
  });
}
