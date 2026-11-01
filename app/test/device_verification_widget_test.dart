import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/ui/device_listing_screen.dart';
import 'package:ring/ui/device_verification_screen.dart';
import 'package:ring/ui/key_backup_recovery_screen.dart';
import 'package:ring/ui/new_device_setup_screen.dart';

void main() {
  testWidgets('device verification buttons call injected actions', (tester) async {
    var bootstrapCalled = false;
    var verifyCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceVerificationScreen(
          bootstrapAction: () async => bootstrapCalled = true,
          verificationRequestAction: () async => verifyCalled = true,
        ),
      ),
    );
    await tester.tap(find.text('Bootstrap cross-signing'));
    await tester.pumpAndSettle();
    expect(bootstrapCalled, isTrue);

    await tester.tap(find.text('開始 QR/Emoji 驗證'));
    await tester.pumpAndSettle();
    expect(verifyCalled, isTrue);
  });

  testWidgets('device listing shows empty', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceListingScreen(
          loadDevices: () async => [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
  });

  testWidgets('key backup recovery submit', (tester) async {
    final values = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: KeyBackupRecoveryScreen(
          onRecover: (key) async => values.add(key),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'recovery-key');
    await tester.tap(find.text('恢復金鑰'));
    await tester.pumpAndSettle();
    expect(values, ['recovery-key']);
    expect(find.textContaining('已嘗試恢復'), findsOneWidget);
  });

  testWidgets('new device setup path B callback', (tester) async {
    var qr = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NewDeviceSetupScreen(
          onNearbyDeviceVerification: () async => qr = true,
        ),
      ),
    );
    await tester.tap(find.text('方式 B：QR code 優先'));
    await tester.pumpAndSettle();
    expect(qr, isTrue);
  });
}
