// 多語言字串層（第五十七批起；**零新依賴**）。
//
// 設計要點：
// * **不引入** `flutter_localizations`／`intl`（新增依賴＝AGENTS.md 必停區，
//   且本機不可編譯 → 無法產生 `gen_l10n` 產物）。改以**自建字串表**：
//   * **key ＝ 繁中原文**（例：`'設定'`）→ 不必管理 ID、翻譯缺漏時自動回落原文。
//   * `AppStrings.en` 為「繁中原文 → 英文」對照表；**分批擴充**。
// * 切換語言＝改 `AppLocaleController` 的 notifier → `MaterialApp` 重建 →
//   所有經 `S.t()` 取值的文字即時更新（**不需重開 App**）。
// * Flutter **內建**元件（日期選擇器等）的字串仍隨系統語言（未引入
//   `flutter_localizations` 前無法切換）→ 屬**已知限制**，寫在
//   `known_problems.md`。
library;

import 'package:flutter/foundation.dart';

import 'package:homing/app_settings.dart';

/// kv key：語言偏好（`'zhTW'`／`'en'`）。
const String kAppLocaleKey = 'app_locale';

/// 支援的語言。
enum AppLocale {
  /// 繁體中文（台灣）——預設。
  zhTW,

  /// 英文。
  en,
}

/// 目前語言（**由 [AppLocaleController] 持有**）。
AppLocale _current = AppLocale.zhTW;

/// 語言切換的 notifier（值改變 → 上層重建 → 文字即時更新）。
final ValueNotifier<AppLocale> appLocaleNotifier =
    ValueNotifier<AppLocale>(_current);

/// 設定目前語言（**不負責持久化**；持久化由呼叫端寫入 kv）。
void setAppLocale(AppLocale locale) {
  if (_current == locale) return;
  _current = locale;
  appLocaleNotifier.value = locale;
}

/// 目前語言。
AppLocale get currentAppLocale => _current;

/// 字串存取點（`S.t('設定')`）。
class S {
  S._();

  /// 英文對照表（key ＝ 繁中原文）。**分批擴充**；查無 → 回落繁中原文。
  static const Map<String, String> en = <String, String>{
    // ── 通知設定 ────────────────────────────────────────────────
    'Android 13+ 需在系統彈框（或系統設定）授權':
        'Android 13+ requires granting permission in the system dialog (or Settings)',
    '請求權限': 'Request permission',
    '關閉＝收到訊息時不發任何通知（App 內提醒不受影響）':
        'Off = no system notification when a message arrives (in-app alerts are unaffected)',
    '開＝通知顯示訊息文字；關＝只顯示「新訊息」（護隱私）':
        'On = the notification shows the message text; Off = only "New message" (more private)',
    '啟用推播': 'Enable push',
    '關閉＝App 不再向 homeserver 註冊推播通道（僅前景收訊息）':
        'Off = the app no longer registers a push channel with the homeserver (foreground only)',
    '推播只帶 event_id，內容由 App 同步後自行解密顯示；FCM 需你自己的 Firebase 專案（設定方式見 README）':
        'Pushes carry only the event_id; content is decrypted by the app after syncing. '
            'FCM requires your own Firebase project (see README for setup)',
    '來電顯示': 'Incoming call display',
    '開＝來電在畫面旁邊以橫幅顯示（可接聽／拒接）；關＝不顯示橫幅，僅系統通知欄提示':
        'On = incoming calls show as a banner beside the chat (answer / decline); '
            'Off = no banner, only a system notification',
    // ── 一般／設定 ──────────────────────────────────────────────
    '設定': 'Settings',
    '外觀設定': 'Appearance',
    '通知設定': 'Notification settings',
    '顯示通知': 'Show notifications',
    '顯示訊息內容': 'Show message content',
    '推播通道': 'Push channel',
    '推播通道：': 'Push channel: ',
    '推播通道：UnifiedPush': 'Push channel: UnifiedPush',
    '推播通道：FCM（Firebase）': 'Push channel: FCM (Firebase)',
    '推播通道：App 直接收（無推播通道）': 'Push channel: App only (no push channel)',
    'FCM（Firebase）': 'FCM (Firebase)',
    'App 直接收（無推播通道）': 'App only (no push channel)',
    '推播由你自選的接收端（例如 ntfy）轉送，不經 Google。':
        'Pushes are relayed by the receiver app you choose (e.g. ntfy), not via Google.',
    '推播經 Google Firebase 轉送；訊息內容不進推播（只帶 event_id）。':
        'Pushes are relayed via Google Firebase; message content is never included (event_id only).',
    '沒有可用的推播通道（未安裝 UnifiedPush 接收端且未設定 Firebase）。App 開啟時仍會即時收到訊息；App 完全結束時不會收到通知。':
        'No push channel available (no UnifiedPush receiver installed and no Firebase configured). '
            'Messages still arrive in real time while the app is open; no notification when it is fully closed.',
    '推播不含訊息內文': 'Pushes carry no message content',
    '推播不帶訊息內文': 'Pushes carry no message content',
    '外觀設定（主題／字型／文字大小／貼圖匯入）':
        'Appearance (theme / font / text size / sticker import)',
    '通知設定（顯示／內容）': 'Notification settings (show / content)',
    '推播通知權限': 'Push notification permission',
    '緊急聯絡人': 'Emergency contacts',
    '資料匯出': 'Export data',
    '帳號停用': 'Deactivate account',
    '原始碼（GitHub）': 'Source code (GitHub)',
    '登出': 'Log out',
    '語言': 'Language',
    '繁體中文（台灣）': 'Traditional Chinese (Taiwan)',
    '英文': 'English',
    '一般': 'General',
    '進階': 'Advanced',
    '帳號': 'Account',
    '關於': 'About',
    'App info': 'App info',
    '封鎖與隱私': 'Blocking & privacy',
    '診斷資訊': 'Diagnostics',
    '離線佇列': 'Offline queue',
    '推播無法投遞': 'Push cannot be delivered',
    'FCM 閘道無法投遞': 'FCM gateway cannot deliver',
    // ── 對話 ────────────────────────────────────────────────────
    '聊天室': 'Chats',
    '聯絡人': 'Contacts',
    '通話': 'Calls',
    '還沒有訊息': 'No messages yet',
    '無法載入訊息：請檢查網路': 'Failed to load messages: check your network',
    '已讀': 'Read',
    '傳送中': 'Sending',
    '回覆': 'Reply',
    '編輯': 'Edit',
    '收回': 'Remove',
    '多選': 'Select multiple',
    '轉寄': 'Forward',
    '查看原始訊息': 'View raw message',
    '設為已讀': 'Mark as read',
    '此聊天室有未讀訊息': 'This chat has unread messages',
    '滑到底部': 'Scroll to bottom',
    '訊息搜尋': 'Search messages',
    '搜尋聊天室': 'Search chats',
    '貼圖': 'Stickers',
    '表情': 'Emoji',
    '相片': 'Photos',
    // ── 通用動作 ────────────────────────────────────────────────
    '確定': 'OK',
    '取消': 'Cancel',
    '儲存': 'Save',
    '刪除': 'Delete',
    '完成': 'Done',
    '關閉': 'Close',
    '確定要刪除嗎？': 'Delete?',
    '複製': 'Copy',
    '分享至外部': 'Share externally',
    '下載': 'Download',
    '重新整理': 'Refresh',
    '載入中': 'Loading',
    '稍候': 'Please wait',
  };

  /// 取字串：目前語言為英文且有翻譯 → 回英文；否則回**原文（繁中）**。
  static String t(String zh) {
    if (_current == AppLocale.en) {
      return en[zh] ?? zh;
    }
    return zh;
  }
}

/// 由本機 kv 還原語言偏好（啟動時呼叫；讀取失敗＝維持預設繁中）。
Future<void> loadAppLocale() async {
  try {
    final raw = await AppSettings.get(kAppLocaleKey);
    if (raw == 'en') {
      setAppLocale(AppLocale.en);
    } else if (raw == 'zhTW') {
      setAppLocale(AppLocale.zhTW);
    }
  } catch (_) {
    // 讀取失敗不影響啟動（維持預設）。
  }
}

/// 切換語言並持久化（設定頁使用）。
Future<void> saveAppLocale(AppLocale locale) async {
  setAppLocale(locale);
  try {
    await AppSettings.set(kAppLocaleKey, locale == AppLocale.en ? 'en' : 'zhTW');
  } catch (_) {
    // 寫入失敗不影響當前 session（下次啟動回到預設）。
  }
}
