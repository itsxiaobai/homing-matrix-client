# BRIDGE_RESEARCH.md — LINE ↔ Matrix 橋接的**現況研究**（不接入、僅供決策）

> **狀態**：**研究筆記（未接入、未安裝、未使用）**。依人類 2026-11-17 指示
> 「橋接先看 https://github.com/beeper/line，但不要急著使用」。
> 本檔只記錄**可查證的外部事實**與**對 Homing 的影響**；**不做法律結論**
> （⚠️服務條款／法遵面向待專業諮詢），也**不建議現在接入**。

---

## 一、查證對象與結果（2026-11-17 實查 GitHub API）

| 項目 | 結果 | 來源 |
|---|---|---|
| 倉庫 | `github.com/beeper/line`（MIT、Go、**bridgev2** 專案） | GitHub API |
| 說明 | 「A bridgev2 project for bridging Matrix and LINE - Intended for use with Beeper」；底層為 `mautrix-go`（衍生自 `mautrix-twilio` 橋） | 倉庫 README |
| 活躍度 | 建立於 2025-12-11；最後推送 **2026-11-16**（活躍）；65 stars／12 forks／23 open issues | GitHub API |
| 授權 | **MIT** | 倉庫 API |
| 部署方式 | ①Beeper 使用者（Docker＋`bbctl` 產生 `config.yaml`／Beeper 簽發 token）②**自架**（Docker＋自備 Matrix homeserver：Synapse／Dendrite／Conduit 等） | README「Setup」 |
| 登入方式 | **LINE 電子郵件／密碼登入**；可開 `network.qr_login: true` 以 **QR Code** 登入；密碼less 帳號在 token 刷新失敗時需再掃 QR | README「Login」 |
| 自我識別 | 橋接**以「LINE Chrome Extension 客戶端」的身分登入**；LINE 同時只允許一個 Chrome Extension session → 與 LINE Chrome 互斥（一方登入會使另一方失效） | README「Known issues」 |
| E2EE | 橋接需在登入時取得**必要的金鑰以進行 E2EE 解密**（Letter Sealing keychain）；2026-02-14 前的版本登入流程已改 → 需重設設定並重新登入 | README 開頭警告＋「Login」 |
| 功能 | 文字／圖片／影片／檔案／語音／音訊／GIF／位置（僅收）／名片（僅收）／提及／已讀／表情（收全、發約 120 個）／回覆／群組／貼圖／連結預覽／刪除訊息／通話通知／離開聊天 | README「Features」 |

---

## 二、對 Homing 的**技術**影響

| 問題 | 結論 |
|---|---|
| Homing 需要改程式嗎？ | **不需要**。橋接在 homeserver 端表現為**普通的 Matrix 使用者與房間** → Homing 作為 Matrix 客戶端**零改動**即可與橋接後的 LINE 對話。 |
| 能與既有 Homing 功能並存嗎？ | 可以，但**加密語意會變**：橋接端已解密 LINE 的端對端加密 → 該房間在 homeserver 側**不再是端對端加密**（Homing 會看到房間 `room.encrypted == false`）。對方是 LINE 時本來就非 E2EE（雙向皆可讀）→ 與 Homing 的既有「非加密房」處理一致。 |
| 隱私揭露 | `PRIVACY.md` §5「橋接（如 LINE）」已寫「經橋接的對話在橋接伺服器上以明文處理」→ **既有揭露已涵蓋**；若正式提供接入指引，需再補：橋接持有 LINE 帳號憑證並解密 LINE E2EE（Letter Sealing）。 |

---

## 三、風險（為什麼「不要急著使用」）

1. **憑證與帳號風險**：橋接需要使用者的 **LINE 密碼或 QR 登入**，且以「Chrome Extension 客戶端」身分使用 → LINE 端**可能**視為非官方存取。
   ⚠️ 是否違反 LINE 服務條款、是否導致帳號限制 → **待專業諮詢，Agent 不下結論**。
2. **E2EE 邊界**：橋接端解密 LINE 的 E2EE → 對 Homing 使用者而言，「LINE 對話的端對端加密」在橋接處**終止**（需在隱私聲明明示）。
3. **維運成本（與藍圖衝突）**：橋接是**獨立的 Docker 服務**（＋ homeserver 端設定）→ 藍圖 §「絕對不要做：引入需要持續維運的系統」→ **需人類明確例外授權**。
4. **可用性風險**：上游活跃但屬第三方專案（MIT → 可 fork）；LINE 端協定變動會導致橋接失效。
5. **人類的要求**：自有橋接作**保險**（不依賴第三方橋接也能運作）→ 但**自建橋接同樣需要 LINE 帳號存取權**，風險等價、只是程式碼自主與可控。

---

## 四、若人類日後要推進，最小可行路徑（**提案，未動工**）

| 步驟 | 內容 | 需要人類決定的事 |
|---|---|---|
| 1 | **不接入**：Homing 端零改動；僅在文件中說明「使用者可自行部署橋接後連上」 | 是否要在 README 加「外部橋接」說明（可能反而助長違規使用）→ **建議不加** |
| 2 | 自架橋接：fork `beeper/line`（MIT）＋改為最小自用版本（僅訊息／媒體／群組），**不**含通話通知等高風險功能 | 是否接受「自架橋接＝需維運」→ 藍圖例外授權 |
| 3 | 憑證處理：橋接的設定檔（含 LINE 憑證）**不得**進版控；部署文件要求使用者自備 | 部署與更新責任歸屬（使用者自負 vs 專案提供） |
| 4 | 若 Homing 端要**顯示**「此房間經橋接」→ 需讀 `m.bridge` 類 state／房間別名（官方 bridge 慣例）→ 屬**新增功能**，需另開批次 | 是否需要此標示（透明性 vs 複雜度） |

---

## 五、結論（給決策用）

- **現況**：有一個**活躍、MIT、可自架**的 LINE↔Matrix 橋接存在；Homing 作為客戶端**零改動**即可對接。
- **但**：憑證／帳號風險、E2EE 邊界、維運成本三項都需人類承擔與授權 → **維持「研究，不接入」**。
- **對 Homing 的近期優先度**：**低**。Homing 自己的核心（E2EE 聊天、效能、平板、離線快取）都還未收尾 → 橋接屬「擴張型」目標，排在核心之後。
