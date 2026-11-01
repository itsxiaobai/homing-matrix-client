// 任務：Phase 1 / 1.3 — 登入畫面骨架（草案，待人類設計）
// 依 AGENTS.md UI 規則：無樣式／最小樣式、不寫死寬度、文案與版面待定稿。
// 註冊：matrix.org 已關閉客戶端註冊，改以系統瀏覽器開啟伺服器網頁註冊頁。
// 1.4 前置：登入成功後回呼**持久化 Client**，導向訊息列表（1.4 skeleton）。
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth.dart';
import '../client_factory.dart';

/// 開啟外部 URL 的抽象（供測試注入）。
typedef UrlOpener = Future<bool> Function(Uri url);

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.homeserver,
    this.login,
    this.onLoggedIn,
    this.resolveRegistrationPage,
    this.openUrl,
  });

  final Uri homeserver;
  final PasswordLogin? login;

  /// 登入成功後的出口：回呼持久的 Client；未提供時僅顯示提示（1.3 骨架行為）。
  final void Function(Client client)? onLoggedIn;

  final RegistrationPageResolver? resolveRegistrationPage;
  final UrlOpener? openUrl;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _homeserverController =
      TextEditingController(text: widget.homeserver.toString());
  final _userController = TextEditingController();
  final _passwordController = TextEditingController();

  String? _message;
  bool _busy = false;
  bool _registrationBusy = false;
  bool _checkingServer = false;

  @override
  void dispose() {
    _homeserverController.dispose();
    _userController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Uri _currentHomeserver() {
    final text = _homeserverController.text.trim();
    if (text.isEmpty) return widget.homeserver;
    return Uri.tryParse(text) ?? widget.homeserver;
  }

  Future<void> _onCheckServer() async {
    setState(() {
      _checkingServer = true;
      _message = null;
    });
    final err = await checkServer(_currentHomeserver());
    if (!mounted) return;
    setState(() {
      _checkingServer = false;
      _message = err ?? '伺服器連線正常';
    });
  }

  Future<void> _onLogin() async {
    final homeserver = _currentHomeserver();
    final userInput = _userController.text.trim();
    final password = _passwordController.text;
    if (userInput.isEmpty || password.isEmpty) {
      setState(() => _message = '請輸入帳號與密碼');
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
              TextField(
                controller: _homeserverController,
                enabled: !busy && !_checkingServer,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Homeserver 位址'),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: (busy || _checkingServer) ? null : _onCheckServer,
                    child: Text(_checkingServer ? '測試中…' : '測試連線'),
                  ),
                ],
              ),
              Text('伺服器：${widget.homeserver}'),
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
