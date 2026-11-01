import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/ui/new_device_verification_flow_screen.dart';

void main() {
  testWidgets('QR priority invokes scanner', (tester) async {
    var qrCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NewDeviceVerificationFlowScreen(
          qrScanner: () async {
            qrCalled = true;
            return 'scanned-value';
          },
        ),
      ),
    );
    await tester.tap(find.text('优先：扫描 QR'));
    await tester.pumpAndSettle();
    expect(qrCalled, isTrue);
expect(find.textContaining('掃描成功'), findsOneWidget);
  });

  testWidgets('emoji fallback callback fires', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: NewDeviceVerificationFlowScreen(
          emojiVerify: (code) async => calls.add(code),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'emoji-code');
    await tester.tap(find.text('備援：emoji'));
    await tester.pumpAndSettle();
    expect(calls, ['emoji-code']);
  });

  testWidgets('recovery key last resort callback fires', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: NewDeviceVerificationFlowScreen(
          recoveryKey: (key) async => calls.add(key),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'recovery-key');
    await tester.tap(find.text('最後：輸入 recovery key'));
    await tester.pumpAndSettle();
    expect(calls, ['recovery-key']);
  });
}
