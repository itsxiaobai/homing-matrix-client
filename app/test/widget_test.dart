// 基本煙霧測試（原為 flutter create 的 counter demo 測試；
// 批次 I②：登入頁整合伺服器選擇＋帳密，主流程直接進 LoginScreen）。
import 'package:flutter_test/flutter_test.dart';

import 'package:ring/main.dart';

void main() {
  testWidgets('RingApp 顯示登入骨架畫面', (WidgetTester tester) async {
    await tester.pumpWidget(const RingApp(vodozemacReady: false));

    expect(find.text('登入'), findsWidgets);
    expect(find.text('Homeserver 位址'), findsOneWidget);
    expect(find.text('前往網頁註冊'), findsOneWidget);
  });
}
