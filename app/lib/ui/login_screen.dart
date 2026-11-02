// 任務：Phase 1 / 1.3 — 登入畫面骨架（草案，待人類設計）
// 依 AGENTS.md UI 規則：無樣式／最小樣式、不寫死寬度、文案與版面待定稿。
// 註冊：matrix.org 已關閉客戶端註冊，改以系統瀏覽器開啟伺服器網頁註冊頁。
// 1.4 前置：登入成功後回呼**持久化 Client**，導向訊息列表（1.4 skeleton）。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth.dart';
import '../client_factory.dart';
import '../homeserver_url.dart';
import 'connect_screen.dart' show HomeserverPreset;

/// 開啟外部 URL 的抽象（供測試注入）。
typedef UrlOpener = Future<bool> Function(Uri url);

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.homeserver,
    this.login,
    this.checkServer,
    this.onLoggedIn,
    this.resolveRegistrationPage,
    this.openUrl,
  });

  /// 批次 I②：自選 homeserver 一併放進登入頁；不提供時＝matrix.org 預設。
  final Uri? homeserver;
  final PasswordLogin? login;

  /// 批次 I②：「測試連線」與登入合併——送出時**先檢查後登入**（自動完成步驟，
  /// 人類指示「使用者只須輸入帳號密碼即自動完成步驟」）。可注入以供測試。
  final Future<String?> Function(Uri homeserverUrl)? checkServer;

  /// 登入成功後的出口：回呼持久的 Client；未提供時僅顯示提示（1.3 骨架行為）。
  final void Function(Client client)? onLoggedIn;

  final RegistrationPageResolver? resolveRegistrationPage;
  final UrlOpener? openUrl;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _homeserverController = TextEditingController(
    text: (widget.homeserver ?? defaultHomeserver).toString(),
  );
  final _userController = TextEditingController();
  final _passwordController = TextEditingController();

  /// 批次 I②：伺服器預設選項（與 ConnectScreen 同枚舉；預設 matrix.org）。
  HomeserverPreset _preset = HomeserverPreset.matrixOrg;

  String? _message;
  bool _busy = false;
  bool _registrationBusy = false;

  @override
  void dispose() {
    _homeserverController.dispose();
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Uri _currentHomeserver() {
    final text = _homeserverController.text.trim();
    if (text.isEmpty) return widget.homeserver ?? defaultHomeserver;
    return Uri.tryParse(text) ?? (widget.homeserver ?? defaultHomeserver);
  }

  /// 批次 I②：預設選項切換（同 ConnectScreen 行為；RING 自架＝尚未提供）。
  void _selectPreset(HomeserverPreset? preset) {
    if (preset == null) {
      return;
    }
    setState(() {
      _preset = preset;
      _message = null;
      switch (preset) {
        case HomeserverPreset.matrixOrg:
          _homeserverController.text = defaultHomeserver.toString();
        case HomeserverPreset.custom:
          _homeserverController.clear();
        case HomeserverPreset.ringSelfHosted:
          _homeserverController.clear();
          _message = 'RING 自架伺服器尚未架設；目前請使用 matrix.org 或自訂 homeserver。';
      }
    });
  }

  /// 批次 I②：一站式送出＝**先測試連線、再登入**（失敗即停在錯誤訊息，不登入）。
  Future<void> _onLogin() async {
    if (_preset == HomeserverPreset.ringSelfHosted) {
      setState(() {
        _message = 'RING 自架伺服器尚未架設；目前請使用 matrix.org 或自訂 homeserver。';
      });
      return;
    }
    final uri = parseUserHomeserverUrl(_homeserverController.text) ??
        _currentHomeserver();

    setState(() {
      _busy = true;
      _message = null;
    });
    // 先測（官方 checkServer：不落地）；失敗不進登入。
    String? preError;
    try {
      preError = await (widget.checkServer ?? checkServer)(uri);
    } catch (_) {
      preError = '無法連線：請檢查位址與網路';
    }
    if (!mounted) {
      return;
    }
    if (preError != null) {
      setState(() {
        _busy = false;
        _message = '連線測試失敗：$preError';
      });
      return;
    }

    final homeserver = uri;
    final userInput = _userController.text.trim();
    final password = _passwordController.text;
    if (userInput.isEmpty || password.isEmpty) {
      setState(() {
        _busy = false;
        _message = '請輸入帳號與密碼';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });

    String? error;
    Client? client;
    try {
      client = await (widget.login ?? loginWithPassword)(
        homeserver: homeserver,
        user: normalizeUserId(userInput, homeserver),
        password: password,
      );
    } on MatrixException catch (e) {
      error = _loginErrorMessage(e);
    } catch (_) {
      error = '無法連線：請檢查網路或稍後再試';
    }

    if (!mounted) {
      return;
    }

    if (error == null && widget.onLoggedIn != null) {
      widget.onLoggedIn!(client!);
      if (mounted) setState(() => _busy = false);
      return;
    }

    setState(() {
      _busy = false;
      _message = error ?? '已登入：${client!.userID}（本階段不導航）';
    });
  }

  Future<void> _onOpenRegistration() async {
    setState(() {
      _registrationBusy = true;
      _message = null;
    });

    Uri? url;
    String? error;
    final hs = _currentHomeserver();
    try {
      url = await (widget.resolveRegistrationPage ?? resolveRegistrationPage)(
        hs,
      );
    } catch (_) {
      url = null;
    }

    if (url == null) {
      error = '此伺服器未提供網頁註冊資訊；請洽伺服器管理員。';
    } else {
      final opened = await (widget.openUrl ?? _launch)(url);
      if (!opened) {
        error = '無法開啟瀏覽器，請手動前往：$url';
      }
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _registrationBusy = false;
      _message = error;
    });
  }

  Future<bool> _launch(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  String _loginErrorMessage(MatrixException e) {
    switch (e.error) {
      case MatrixError.M_FORBIDDEN:
        return '帳號或密碼錯誤';
      case MatrixError.M_USER_DEACTIVATED:
        return '此帳號已停用';
      case MatrixError.M_LIMIT_EXCEEDED:
        return '嘗試次數過多，請稍後再試';
      default:
        return '登入失敗（${e.error}）';
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy || _registrationBusy;
    return Scaffold(
      appBar: AppBar(title: const Text('登入')), // 文案待 UI 定稿
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 批次 I②：伺服器預設選項（草案；文案與样式待人類設計定稿）。
              Text('伺服器', style: Theme.of(context).textTheme.labelLarge),
              ...[
                for (final preset in HomeserverPreset.values)
                  ListTile(
                    title: Text(
                      preset == HomeserverPreset.ringSelfHosted
                          ? '${preset.label}（尚未提供）'
                          : preset.label,
                    ),
                    dense: true,
                    leading: Icon(
                      _preset == preset
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: busy ? null : () => _selectPreset(preset),
                  ),
              ],
              TextField(
                controller: _homeserverController,
                enabled: !busy,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Homeserver 位址'),
              ),
              Text('伺服器：${_currentHomeserver()}'),
              TextField(
                controller: _userController,
                enabled: !busy,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: '帳號（@user:伺服器 或 user）',
                ),
              ),
              TextField(
                controller: _passwordController,
                enabled: !busy,
                obscureText: true,
                onSubmitted: (_) => _onLogin(),
                decoration: const InputDecoration(labelText: '密碼'),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: busy ? null : _onLogin,
                    child: Text(_busy ? '登入中…' : '登入'),
                  ),
                  TextButton(
                    onPressed: busy ? null : _onOpenRegistration,
                    child: Text(
                      _registrationBusy ? '開啟註冊頁…' : '前往網頁註冊',
                    ),
                  ),
                ],
              ),
              if (_message != null) Text(_message!),
              // 註冊說明（文案待 UI 定稿）
              const Text('註冊由伺服器網頁處理，完成後回到此畫面登入。'),
            ],
          ),
        ),
      ),
    );
  }
}
