# NEXT_GOALS.md — 待完成目標說明（2026-11-17 盤點）

> **用途**：把「尚待完成／待人類決定／只能實機驗收」的項目集中在一處，供之後逐項處理。
> 本檔只做**盤點與提案**，不代表已排定順序；每項動工前仍依 `AGENTS.md` 取得授權。
> 現況以 `PROGRESS.md` 最新批次為準；已知問題細節見 `known_problems.md`。
> CI：push/PR 會觸發 `license-check-and-vulnerability-scan`（analyze/test/license/osv）；
> **不**做 APK 編譯（build-apk job 已移除）。

---

## A. Agent 可完成（不編譯、不需人類決定）

| # | 項目 | 現況 | 動作 |
|---|---|---|---|
| A1 | 無障礙：所有按鈕可朗讀功能說明 | ✅ **已完成**（第五十九批）：35 個 `a11yButton` 包裹（全部有 tooltip 的 IconButton），另補 2 個缺失 tooltip（編輯自訂主題色／刪除主題）＋翻譯 | 待實機 TalkBack 驗收（C 類） |
| A2 | PRIVACY 草稿備註（離線快取明文／已刪訊息媒體） | ✅ **已完成**（第五十九批）：加入待人工覆核備註 | 待人工定稿（B 類） |
| A3 | 文件同步（PROGRESS／known_problems／DEVICE_VERIFY） | ✅ 持續 | 例行 |

> 2026-11-17 人類最終指示「**CI check 還是要走，但不再編譯**」→ CI workflow
> 恢復 push/PR 觸發（analyze/test/license/osv 每次 push 都跑），**build-apk job
> 已移除**（不編譯、不出包）；commit 不加 `[skip ci]`。

---

## B. 需要人類決定（Agent 不自行決定；每項含建議）

| # | 目標 | 現況／阻塞 | 選項 | 建議 |
|---|---|---|---|---|
| B1 | **配色無障礙 4 組未達 WCAG AA** | 次要文字 `#808080` on 白底 3.95:1／on 搜尋列 2.33:1；白字／主文字 on 緊急紅 `#E8384F` 4.11／3.59:1（量測工具 `dart run tool/check_contrast.dart`）；CI 對比步驟為 `continue-on-error` | ①調深次要文字（如 `#6B6B6B`）②改緊急紅（需維持「LINE 緊急紅」既定值）③大字級（≥18pt 門檻 3.0 → 4.11 可過） | 先處理次要文字兩組（最差 2.33:1），緊急紅維持原值並改大字級 |
| B2 | **FCM 最終路徑** | 舊版 Google FCM HTTP 端點實測 404（已停用）；v1 需 service account 短效 token，Matrix `http` pusher 的靜態 `data.auth` 用不了；**你的 UP 已通** | ①維持 UnifiedPush 為主，FCM 不投入（目前狀態）②自架 FCM v1 轉送端（需 service account＋**長期維運**）③其他 Matrix 相容閘道 | ①。除非有明確需求要覆蓋沒有 UP 接收端的用戶 |
| B3 | **公開化收尾** | LICENSE 版權主體未填；SECURITY 信箱（你說之後）；PRIVACY／THREAT_MODEL／ARCHITECTURE 草稿未定稿；DESIGN.md 為人類維護；repo 仍 private | 逐項提供／定稿 | 先填 LICENSE 版權主體與 SECURITY 信箱（上架前置） |
| B4 | **藍圖正文增補** | 提案文字已備在 PROGRESS 第五十二批（P2.15 通話條目＋Web/desktop 骨架段）；`agent_v1_3.md` 未改（AGENTS.md：改藍圖需明示） | 批准照貼／修改後再貼 | 批准照貼（文件一致性） |
| B5 | **UI 最終定稿** | 🔄 **進行中**（第六十一批：深色＝LINE 近似樣式——取色自 `LINE_ref/` 截圖，皆草案值）：氣泡尾巴未做、聯絡人 Home tab 未重設計、未讀徽章色為近似值、深色下種子色被 LINE 綠覆蓋 | 你驗收深色外觀後給修正方向；定稿後 Agent 照稿落地 |
| B6 | **貼圖「整包」概念／貼圖包分享 3.7** | 目前「我的貼圖」為單張（有 packId 分組）；「整包」語意未定義 | 定義整包＝可整包匯入／刪除／分享 | 待你定義 |
| B7 | **創作者主題包格式定稿** | `THEME_FORMAT.md` v1 草案（已含 colors／assets／icons 130 槽位）；風格凍結待人類 | 審閱定稿 | 待你審 |
| B8 | **顯示事件範圍** | 聊天頁系統事件（成員加入／改名等）被過濾，顯示範圍未界定 | 定義要顯示哪些 | 待你界定 |
| B9 | **CLI 模式** | 完全未定義 | 定義用途（傳訊？管理？桌面終端？） | 待你定義 |
| B10 | **螢幕分享含系統聲音** | flutter_webrtc 1.6.3 未實作 MediaPlaybackCapture → 需改 plugin／新依賴（必停） | ①維持現狀（麥克風收音）②改 plugin ③桌面版再說 | ① |
| B11 | **LINE → Matrix 橋接** | 已研究 `beeper/line`（`BRIDGE_RESEARCH.md`）；Homing 端零改動即可對接；自建橋接＝高風險＋維運 | ①不接入②自架第三方橋接③自建橋接作保險 | ①（你已說「不要急著使用」） |
| B12 | **DB 名 `ring` → `homing`** | `client_factory.dart` 固定 `ring.db`；改名會孤立既有本機 DB（需重登） | ①維持②改名（需遷移策略） | ①（現有裝置有資料） |
| B13 | **手機號碼查詢結論** | 你說待定；`DESIGN.md` 由你維護 | 建議寫「不做」（matrix.org 2019 起不保存對映，Synapse 不驗證手機） | 待你定 |
| B14 | **Phase 5 上架** | AGPL × App Store 相容性**待專業諮詢** → iOS 上架全阻塞；Google Play 個人帳號測試要求（官方已確認存在，細節未查）；捐款/IAP 條款 | 專業諮詢後再動 | 阻塞中 |
| B15 | **Phase 7 桌面／Web** | Web/desktop 骨架已交；`flutter_vodozemac` 0.9.1 無 Web 實作 → **Web 端 E2EE 無解** | ①Web 不定稿②發 Notice 但不供敏感通訊③等 SDK 支援 | ②③（PRIVACY 已揭露 Web 無 E2EE） |
| B16 | **無障礙跨類別完整化** | ✅ 第六十二批：按鈕朗讀補齊（35 a11yButton＋10 處 Semantics）。✅ 第六十三批：前庭＝`a11yReduceMotion` helper（跟隨 OS「移除動畫」，App 目前無自訂動畫＝預防性）；動作＝滑動回覆／小反應 chip 皆有長按選單替代路徑；聽覺＝通話狀態全文字顯示。**未完**見下表 A-類待辦 | 未完項如下 |

## A2-類：無障礙未完項（第六十三批盤點；需人類決策或不可現在做）

| # | 項目 | 障礙類別 | 阻塞原因／選項 |
|---|---|---|---|
| A2-1 | 配色對比 4 組未達 WCAG AA | 視覺（低視能） | 你決策（B1 同案）：調深次要文字／改緊急紅／大字級豁免 |
| A2-2 | TalkBack 實機朗讀驗收（J21） | 視覺 | 只能你那台實機 |
| A2-3 | 貼圖 GIF 自動播放的「暫停／靜態首幀」開關 | 前庭 | 需自製 GIF 幀控制（不改動一般使用者預設＝自動播放）；要新邏輯，待你點頭 |
| A2-4 | 反應 chip 觸控目標偏小（高約 24dp） | 動作 | 長按選單已有大鈕替代路徑；若要直接加大 chip＝視覺間距會變（影響一般使用者）→ 你二選一 |
| A2-5 | 視訊通話即時字幕 | 聽覺 | 需語音辨識依賴（必停，需你批准）＋延遲與成本問題；先不做 |
| A2-6 | 外接鍵盤／Switch Access 焦點順序完整盤點 | 動作 | Android 實機才能驗；程式層僅能確保 traversal 順序（Widget 樹順序已自然） |
| A2-7 | 認知：全 App 文案「簡單語言」審查 | 認知 | 文案定稿屬 UI 最終定稿（B5，人類設計）；Agent 不自行改寫定稿文案 |
| A2-8 | 日後任何新動效必須走 `a11yReduceMotion` | 前庭 | 已入規則（`a11y.dart`）；開發規範，非單次任務 |


---

## C. 只能在你那台（可編譯／實機）做 — Agent 不碰

1. `flutter pub get` → **更新 `pubspec.lock`**（matrix 16.0.4／intl）；_release APK versionCode 2056→2057。
2. **效能實測**：載入 500／2000 則 → 是否仍 ANR；讀診斷資訊「效能量測」區 `chat.load`／`chat.plan`。
3. **SDK 升級回歸**：登入／解密／自動初始化＋自我簽章／recovery 還原／貼圖庫／通話（`SDK_UPGRADE_EVAL.md` §七）。
4. **語言切換**（設定→一般→語言→English，連日期選擇器等內建元件）。
5. **離線快取**（先看圖→飛航→再看；設定→離線快取：用量／上限／清除）。
6. **圖示覆換**（含 `icons` 的主題包→套用→底列圖示；換回無 icons 主題→還原）。
7. **TalkBack**（聽「滑到底部」「重新整理」等按鈕說明）。

---

## D. 暫緩／不做（已記錄，不主動重啟）

- **平板介面重新設計**：你 2026-11-17 指示「先照原樣，之後再改」。
- **羊和鴿子 IP 重設計**：設計類，待你的人類設計稿。
- **公開 repo push**：0.3 未結；目前只推 private `homing-tmp` 供審查後手動合併。
- **FCM 端到端**：無 Firebase 憑證的機無法驗；且端點已 404（見 B2）。
- **橋接**：研究完維持不接入（見 B11）。

---

## E. 已完成的近期目標（供對照，不必再做）

效能視覺化／量測工具、matrix SDK 16.0.4 升級（minSdk 24＝Android 7.0 釘住）、
i18n 全量（441 處／346 字串／373 譯）、離線快取方案 A（LRU／512MB／清除）、
圖示 130 槽位全部替換、無障礙按鈕朗讀、貼圖不可分享（著作權）、收回即時更新、
樂觀送出、本機編輯立即套用、FCM 端點查證、藍圖 §十五多項查證收案。
