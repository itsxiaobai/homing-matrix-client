// 任務：Phase 0 / 0.10 — 應用入口：進入「選擇 homeserver」骨架畫面
// Phase 1 / 1.3：連線成功後導向登入畫面（網頁註冊連結由伺服器提供）。
// 2026-10-31（人類批准）：啟動時嘗試還原既有 session（方案 C 持久化），
//   成功則直接進主殼（MainShell：聊天／聯絡人／設定），避免每次重新登入。
// 2026-11-01（UI 重構，人類 LINE_ref 標註）：登入成功／還原 session 改導向
//   MainShell（底部 3 tab）。
// 主題（人類決策 2026-10-31）：預設種子色 #FFBD9F；裝置支援時採 dynamic color（Android 12+
// 系統取色，dynamic_color 2.1.0），不支援時 fallback 為種子色；使用者自訂主題留待後續階段。
// 版面骨架仍為「草案，待人類設計」；元件不寫死寬度。
// 1.5（人類批准 2026-10-31）：啟動時先載入官方 vodozemac 加密引擎
// （`vod.init()` 僅呼叫 SDK 官方初始化；不寫任何加密／金鑰邏輯）。
// 引擎未就緒時 App 仍可運作（僅無加密，與現狀一致）。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;

import 'package:matrix/matrix.dart';

import 'client_factory.dart';
import 'ui/connect_screen.dart';
import 'ui/login_screen.dart';
import 'ui/main_shell.dart';
import 'app_settings.dart';

/// 人類指定之品牌種子色（2026-10-31；不採用 LINE 綠）
const _ringSeedColor = Color(0xFFFFBD9F);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final vodReady = await _initVodozemac();
  final restored = await _tryRestoreSession();
  final seedHex = await AppSettings.get('theme_seed_color');
  runApp(RingApp(vodozemacReady: vodReady, restoredClient: restored, seedColorHex: seedHex));
}

/// 載入官方 vodozemac 原生引擎；失敗不阻擋 App（僅無加密）。
Future<bool> _initVodozemac() async {
  try {
    await vod.init();
    return true;
  } catch (e, s) {
    // ignore: avoid_print
    print('vodozemac init failed: $e\n$s');
    return false;
  }
}

/// 嘗試還原既有 session（方案 C：sqflite + secure storage）。
/// 失敗／無 session → 回傳 null，走正常登入流程。
Future<Client?> _tryRestoreSession() async {
  try {
    final client = await createPersistentClient();
    await client
        .init(waitUntilLoadCompletedLoaded: false)
        .timeout(const Duration(seconds: 8));
    // 確保 cross-signing / 裝置金鑰與帳號資料（SSSS secret refs）已載入，
    // 否則恢復流程的 selfSign 會被跳過、裝置維持未驗證。
    if (client.userDeviceKeysLoading != null) {
      await client.userDeviceKeysLoading!.timeout(const Duration(seconds: 5)).catchError((_) {});
    }
    if (client.accountDataLoading != null) {
      await client.accountDataLoading!.timeout(const Duration(seconds: 5)).catchError((_) {});
    }
    if (client.isLogged()) return client;
    return null;
  } catch (_) {
    return null;
  }
}

class RingApp extends StatelessWidget {
  const RingApp({super.key, required this.vodozemacReady, this.restoredClient, this.seedColorHex});

  /// vodozemac 官方引擎是否成功載入（供診斷／後續畫面使用；目前不影響導向）。
  final bool vodozemacReady;

  /// 啟動時還原的既有 session（若有）。
  final Client? restoredClient;

  /// 使用者自訂種子色（hex 字串，null 則用預設 #FFBD9F）。
  final String? seedColorHex;

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => _buildRoot(lightDynamic, darkDynamic),
    );
  }

  Widget _buildRoot(ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
    final dynamicAvailable = lightDynamic != null && darkDynamic != null;
    final Widget home = restoredClient != null
        ? MainShell(client: restoredClient!)
        : Builder(
            builder: (context) => ConnectScreen(
              onHandled: (resolvedUrl) {
                // 1.3：連線成功後進入登入畫面（註冊由伺服器網頁處理）。
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LoginScreen(
                      homeserver: resolvedUrl,
                      onLoggedIn: (client) {
                        // 1.4：登入成功 → 主殼（聊天列表 tab）。
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) => MainShell(client: client),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          );
    final Widget root = MaterialApp(
      title: 'RING', // 文案／字型待 UI 定稿
      theme: dynamicAvailable
          ? _fromScheme(lightDynamic)
          : _fromSeed(Brightness.light),
      darkTheme: dynamicAvailable
          ? _fromScheme(darkDynamic)
          : _fromSeed(Brightness.dark),
      themeMode: ThemeMode.system,
      home: home,
    );
    return root;
  }

  Color get _seedColor {
    if (seedColorHex == null) return _ringSeedColor;
    final hex = seedColorHex!.replaceFirst('#', '');
    final val = int.tryParse(hex, radix: 16);
    if (val == null) return _ringSeedColor;
    return Color(val | 0xFF000000);
  }

  ThemeData _fromSeed(Brightness brightness) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: brightness,
        ),
      );

  ThemeData _fromScheme(ColorScheme scheme) =>
      ThemeData(useMaterial3: true, colorScheme: scheme);
}
