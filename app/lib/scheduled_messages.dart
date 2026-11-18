// 第六十九批（人類指示「實作所有需移植功能」）— F-2/P1 預約訊息。
//
// Matrix 協定沒有「預約送出」→ 純 client 側：本機 KV 存 (roomId, text, dueAt)，
// 前景 Timer 到期呼叫 SDK 官方 `Room.sendTextEvent`（封裝在 MainShell）。
// ⚠️ 限制：Dart Timer 在 App 被系統凍結／殺掉時不會觸發 → 重新啟動時
// 由 MainShell 的週期掃描補送（到期即送）。不新增依賴、不碰加密邏輯。
//
// 本檔只做**純邏輯＋AppSettings 讀寫**，可單元測試（不啟動 Timer）。

import 'dart:convert';

import 'app_settings.dart';

/// 預約訊息 kv key（JSON array）。
const String kScheduledMessagesKey = 'scheduled_messages';

class ScheduledMessage {
  const ScheduledMessage({
    required this.id,
    required this.roomId,
    required this.text,
    required this.dueAt,
  });

  /// 本機唯一 id（時間戳＋隨機碼足夠；不涉及安全性）。
  final String id;
  final String roomId;
  final String text;

  /// 到期時間（millisecondsSinceEpoch，本地時區）。
  final int dueAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'roomId': roomId,
        'text': text,
        'dueAt': dueAt,
      };

  static ScheduledMessage? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final roomId = value['roomId'];
    final text = value['text'];
    final dueAt = value['dueAt'];
    if (id is! String ||
        roomId is! String ||
        text is! String ||
        dueAt is! int) {
      return null;
    }
    if (id.isEmpty || roomId.isEmpty || text.isEmpty) return null;
    return ScheduledMessage(
      id: id,
      roomId: roomId,
      text: text,
      dueAt: dueAt,
    );
  }
}

/// 解析 kv 字串；格式錯誤一律回空清單（不讓壞資料炸掉 App）。
List<ScheduledMessage> parseScheduledMessages(String? raw) {
  if (raw == null || raw.isEmpty) return const <ScheduledMessage>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const <ScheduledMessage>[];
    final result = <ScheduledMessage>[];
    for (final item in decoded) {
      final parsed = ScheduledMessage.fromJson(item);
      if (parsed != null) result.add(parsed);
    }
    return result;
  } on Object {
    return const <ScheduledMessage>[];
  }
}

/// 序列化（有序；到期時間相同的維持插入順序）。
String encodeScheduledMessages(List<ScheduledMessage> messages) =>
    jsonEncode([for (final m in messages) m.toJson()]);

/// 回傳 `dueAt <= now` 的項目（純函式，供 Timer/測試共用）。
List<ScheduledMessage> dueScheduledMessages(
  List<ScheduledMessage> messages,
  int now,
) =>
    messages.where((m) => m.dueAt <= now).toList();

/// 讀取本機預約清單。
Future<List<ScheduledMessage>> loadScheduledMessages() async {
  try {
    return parseScheduledMessages(await AppSettings.get(kScheduledMessagesKey));
  } on Object {
    return const <ScheduledMessage>[];
  }
}

/// 整份寫回（讀改寫在同一個 non-async 介面便可測試排序／去重）。
Future<void> saveScheduledMessages(List<ScheduledMessage> messages) async {
  await AppSettings.set(kScheduledMessagesKey, encodeScheduledMessages(messages));
}

/// 新增一筆（id 不能重複；重複視為更新）。
Future<void> addScheduledMessage(ScheduledMessage message) async {
  final all = await loadScheduledMessages();
  final next = <ScheduledMessage>[
    ...all.where((m) => m.id != message.id),
    message,
  ]..sort((a, b) => a.dueAt.compareTo(b.dueAt));
  await saveScheduledMessages(next);
}

/// 取消（依 id）。
Future<void> removeScheduledMessage(String id) async {
  final all = await loadScheduledMessages();
  await saveScheduledMessages(all.where((m) => m.id != id).toList());
}
