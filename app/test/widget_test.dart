// 基本煙霧測試（原為 flutter create 的 counter demo 測試；
// 因任務 0.10 移除 MyApp，現改為驗證 RingApp 進入 homeserver 骨架畫面）。
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/main.dart';

void main() {
  testWidgets('RingApp 顯示 homeserver 骨架畫面', (WidgetTester tester) async {
    await tester.pumpWidget(const RingApp(vodozemacReady: false));

    expect(find.text('選擇 homeserver'), findsOneWidget);
    expect(find.text('homeserver 位址'), findsOneWidget);
    expect(find.text('檢查連線'), findsOneWidget);
  });
}
