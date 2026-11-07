// 批次十六 v0 — 緊急示警（PWS RSS）：官方 NCDR「民生示警公開資料平台」
// 聚合 Atom feed。零新依賴：dart:io HttpClient ＋ 手寫迷你 Atom 剝析
//（官方 feed 為機器產生的固定結構；解析全程 try/catch，失敗回空清單不出錯）。
//
// 官方規則依循（alerts.ncdr.nat.gov.tw 開發專區 CAPATOMfeedRules.pdf、
// alerts-rss 頁，查證 2026-11-07）：
//   1. 僅取 cap:status=Actual（官方明示 cap:status=test 勿用於對外產品）。
//   2. 以 entry <id> 辨識同一示警（避免重複接收同一則）。
//   3. 解析 cap:expires 判斷示警是否仍生效（feed 目錄回溯 7 天，會含過期項）。
//   4. cap:msgType=Cancel（撤銷）不顯示。
//
// 授權：feed 自帶 <rights>Public Domain</rights>；其政府資料開放平臺資料集
// 以「政府資料開放授權條款-第1版」登錄（依顯名義務，UI 必須標示資料來源，
// 見 kEmergencyFeedAttribution ＋ rooms_screen 免責文案）。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 官方聚合端點（單一「所有示警」feed；2026-11-07 實測 HTTP 200、
/// application/xml、無需登入與金鑰；平台每分鐘更新）。
const String kEmergencyFeedUrl =
    'https://alerts.ncdr.nat.gov.tw/RssAtomFeeds.ashx';

/// 顯名聲明（政府資料開放授權條款第 3 條(二)：未盡顯名標示義務者，視為
/// 自始未取得授權）→ 由 rooms_screen 橫幅下方顯示。
const String kEmergencyFeedAttribution =
    '資料來源：國家災害防救科技中心 民生示警公開資料平台（政府資料開放授權條款）';

/// 僅顯示高風險類別（人類決定 2026-11-07「僅高風險類別」；**清單為草案**，
/// 待人類指定／增修——改這一個常數即可）。
const List<String> kHighRiskCategories = <String>[
  '地震速報',
  '地震報告',
  '海嘯',
  '颱風',
  '淹水',
  '土石流',
  '疏散避難',
];

/// 一則示警（解析後的最小欄位集）。
class EmergencyAlert {
  const EmergencyAlert({
    required this.id,
    required this.category,
    required this.sender,
    required this.summary,
    required this.link,
    required this.sent,
    required this.expires,
  });

  final String id; // entry id（官方示警識別碼，去重用）
  final String category; // 示警類別（entry title／category term）
  final String sender; // 發布機關（author，例：中央氣象署／水利署）
  final String summary; // 純文字內容（去 HTML 標籤）
  final String link; // 原始 .cap 檔 URL
  final DateTime? sent; // entry updated
  final DateTime? expires; // cap:expires（過期判斷）
}

/// 抓取官方聚合 feed，回傳「Actual＋未過期＋高風險類別」條目（sent 新→舊排序）。
/// 任何網路／解析失敗皆回空清單（不丟錯、不出錯；下次輪詢重試）。
Future<List<EmergencyAlert>> fetchEmergencyAlerts({
  HttpClient? httpClient,
  Duration timeout = const Duration(seconds: 20),
  DateTime? now,
  List<String> categories = kHighRiskCategories,
}) async {
  final HttpClient own = httpClient ?? HttpClient();
  try {
    final req = await own
        .getUrl(Uri.parse(kEmergencyFeedUrl))
        .timeout(timeout);
    req.headers.set(HttpHeaders.acceptHeader, 'application/xml');
    req.headers.set(HttpHeaders.userAgentHeader, 'Ring/1.0 (emergency feed)');
    final resp = await req.close().timeout(timeout);
    if (resp.statusCode != 200) {
      // 非正常回應：不重試轟炸，回空（下次輪詢再取）。
      await resp.drain<void>();
      return const [];
    }
    final bytes = <int>[];
    await for (final chunk in resp) {
      bytes.addAll(chunk);
      if (bytes.length > 4 * 1024 * 1024) {
        // 異常超大回應：放棄本次（防呆）。
        await resp.drain<void>();
        return const [];
      }
    }
    final xml = utf8.decode(bytes, allowMalformed: true);
    final all = _parseAtomFeed(xml, now ?? DateTime.now().toUtc());
    // 高風險類別過濾（title 含關鍵字即命中）。
    return [
      for (final a in all)
        if (categories.any((k) => a.category.contains(k))) a,
    ];
  } on Object {
    return const [];
  } finally {
    // 僅在自行建立 client 時關閉（測試可注入共用 client）。
    if (httpClient == null) {
      own.close(force: true);
    }
  }
}

List<EmergencyAlert> _parseAtomFeed(String xml, DateTime now) {
  final alerts = <EmergencyAlert>[];
  try {
    final entryRe = RegExp(r'<entry>[\s\S]*?</entry>');
    for (final match in entryRe.allMatches(xml)) {
      final entry = match.group(0) ?? '';
      final id = _tag(entry, 'id');
      if (id.isEmpty) {
        continue; // 無 id 無法去重 → 略過
      }
      final status = _tag(entry, 'cap:status').trim();
      if (status.toLowerCase() != 'actual') {
        continue; // 官方規則：非 Actual（test/Exercise 等）不對外顯示
      }
      final msgType = _tag(entry, 'cap:msgType').trim();
      if (msgType == 'Cancel' || msgType == 'cancel') {
        continue; // 撤銷類條目不顯示
      }
      final expires = _parseFlexible(_tag(entry, 'cap:expires'));
      if (expires != null && !expires.isAfter(now)) {
        continue; // 已過期 → 不顯示
      }
      alerts.add(
        EmergencyAlert(
          id: id,
          category: _tag(entry, 'title').trim(),
          sender: _author(entry),
          summary: _stripTags(_tag(entry, 'summary')),
          link: _link(entry),
          sent: _parseFlexible(_tag(entry, 'updated')),
          expires: expires,
        ),
      );
    }
  } on Object {
    // 解析損毀 → 已收集到的仍可回，或空清單；不出錯。
  }
  alerts.sort((a, b) {
    final at = a.sent?.millisecondsSinceEpoch ?? 0;
    final bt = b.sent?.millisecondsSinceEpoch ?? 0;
    return bt.compareTo(at); // sent 新→舊
  });
  return alerts;
}

String _tag(String xml, String tag) {
  final m = RegExp('<$tag>[\\s\\S]*?</$tag>').firstMatch(xml);
  if (m == null) {
    return '';
  }
  final inner = m.group(0) ?? '';
  final start = inner.indexOf('>');
  final end = inner.lastIndexOf('<');
  if (start < 0 || end <= start) {
    return '';
  }
  return inner.substring(start + 1, end).trim();
}

String _author(String entry) {
  final m = RegExp(r'<author>[\s\S]*?<name>[\s\S]*?</name>[\s\S]*?</author>')
      .firstMatch(entry);
  if (m == null) {
    return '';
  }
  return _stripTags(m.group(0) ?? '');
}

String _link(String entry) {
  final m = RegExp(r'<link[^>]*href="([^"]+)"').firstMatch(entry);
  return m?.group(1) ?? '';
}

/// 去 HTML 標籤＋還原最常見的 XML entities（summary 標為 type="html"，
/// 實測為純文字；此處僅防呆）。
String _stripTags(String raw) {
  var s = raw;
  s = s.replaceAll(RegExp(r'<[^>]+>'), ' ');
  const entities = <String, String>{
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&#39;': "'",
    '&nbsp;': ' ',
  };
  for (final e in entities.entries) {
    s = s.replaceAll(e.key, e.value);
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

/// 解析時間：先試 ISO8601（updated）；失敗再試官方 cap 時間格式
///（機器產生之 zh-TW 表示法：「2026/11/8 下午 11:00:00」12 小時制，
/// 下午 hh→+12h（12 時除外）、上午 12 時→0 時）。
DateTime? _parseFlexible(String raw) {
  if (raw.isEmpty) {
    return null;
  }
  final iso = DateTime.tryParse(raw);
  if (iso != null) {
    return iso;
  }
  final m = RegExp(
    r'(\d{4})[/.\-](\d{1,2})[/.\-](\d{1,2})\s*(上午|下午|早上|中午)?\s*(\d{1,2}):(\d{2})(?::(\d{2}))?',
    multiLine: false,
  ).firstMatch(raw);
  if (m == null) {
    return null;
  }
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  var hour = int.parse(m.group(5)!);
  final minute = int.parse(m.group(6)!);
  final second = int.tryParse(m.group(7) ?? '0') ?? 0;
  final period = m.group(4);
  if (period != null && period.isNotEmpty) {
    if (period == '下午') {
      if (hour != 12) {
        hour += 12;
      }
    } else if (period == '上午' || period == '早上') {
      if (hour == 12) {
        hour = 0;
      }
    }
  }
  try {
    return DateTime(year, month, day, hour, minute, second);
  } on Object {
    return null;
  }
}
