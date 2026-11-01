// UI 重構（依人類 LINE_ref 標註，2026-11-01）— 主殼：底部導航 3 tab。
// 人類決定（2026-11-01）：聊天／聯絡人／設定三 tab；
// 不含 Wallet（RING 無金流）與 Calls（VoIP 未進藍圖，提案 2.15 待人工）。
// 斷點：DESIGN.md §1 — compact（<600dp）為底部分頁列；medium/expanded 版面屬 Phase 7。
// 草案，待人類設計定稿。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

import '../voip/call_manager.dart';
import 'call_screen.dart';
import 'contacts_screen.dart';
import 'group_call_screen.dart';
import 'rooms_screen.dart';
import 'settings_screen.dart';

/// 聯絡人載入抽象（透傳 ContactsScreen；供測試注入）。
typedef ContactsLoader = Future<List<Room>> Function(Client client);

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.client,
    this.loadRooms,
    this.loadContacts,
    this.onLogout,
    this.callManager,
  });

  final Client client;
  final RoomsLoader? loadRooms;
  final ContactsLoader? loadContacts;
  final Future<void> Function(Client client)? onLogout;

  /// 通話管理（P2.15 提案）。缺省時由殼自建；測試可注入以避免初始化 WebRTC 平台層。
  final CallManager? callManager;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  bool _ownCallManager = false;
  bool _incomingOpen = false;
  bool _initFailureShown = false;
  late final CallManager callManager;

  @override
  void initState() {
    super.initState();
    _ownCallManager = widget.callManager == null;
    callManager = widget.callManager ?? CallManager(client: widget.client);
    if (_ownCallManager) {
      callManager.ensureInit();
      if (callManager.callSupportError != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _initFailureShown) {
            return;
          }
          _initFailureShown = true;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('通話功能不可用：${callManager.callSupportError}'),
            ),
          );
        });
      }
    }
    callManager.incomingCall.addListener(_onIncomingChange);
    callManager.incomingGroupCall.addListener(_onIncomingGroupChange);
  }

  @override
  void dispose() {
    callManager.incomingCall.removeListener(_onIncomingChange);
    callManager.incomingGroupCall.removeListener(_onIncomingGroupChange);
    if (_ownCallManager) {
      callManager.dispose();
    }
    super.dispose();
  }

  /// 接聽後靠 CallScreen 自行監聽 session 狀態；來電彈出全螢幕 route（草案；
  /// 背景／鎖屏時的 FCM 推播不在本批，見 PROGRESS.md 記錄）。
  /// 遠端發起的群組通話 → 全螢幕 route 顯示（草案）。
  void _onIncomingGroupChange() {
    final gc = callManager.incomingGroupCall.value;
    if (!mounted || gc == null || _incomingOpen) {
      return;
    }
    _incomingOpen = true;
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => GroupCallScreen(groupCall: gc, manager: callManager),
              fullscreenDialog: true,
            ),
          )
          .whenComplete(() => _incomingOpen = false),
    );
  }


  void _onIncomingChange() {
    final session = callManager.incomingCall.value;
    if (!mounted ||
        session == null ||
        _incomingOpen ||
        callManager.activeCall == session) {
      return;
    }
    _incomingOpen = true;
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => CallScreen(session: session, manager: callManager),
              fullscreenDialog: true,
            ),
          )
          .whenComplete(() => _incomingOpen = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          RoomsScreen(
            client: widget.client,
            loadRooms: widget.loadRooms,
            onLogout: widget.onLogout,
            callManager: callManager,
          ),
          ContactsScreen(
            client: widget.client,
            loadContacts: widget.loadContacts,
            callManager: callManager,
          ),
          SettingsScreen(client: widget.client, onLogout: widget.onLogout),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: '聊天', // 文案待人類定稿
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '聯絡人',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '設定',
          ),
        ],
      ),
    );
  }
}
