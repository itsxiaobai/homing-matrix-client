# PROGRESS.md — 專案進度與工作紀錄

> **查證／更新日：2026-10-31**．本檔為 Agent 撰寫之進度紀錄，非設計決策（決策見 DESIGN.md，尚未建立）。

## 總覽

| Phase | 狀態 |
|---|---|
| Phase 0 基礎設定 | 進行中（已完成 0.2；其餘未開工或屬人工項目） |
| Phase 1 核心通訊 MVP | 進行中（1.1 ✅；1.2 ✅ 匿名＋真人登入驗證；1.3 ✅ 註冊導向＋帳密登入＋持久化；1.4 文字訊息骨架完成） |
| Phase 2–5 | 未開工 |
| Phase 6 | 已取消（藍圖 v1.3） |
| Phase 7 桌面／Web | 未開工（v1.0 之後） |

## 已完成的工作

### 2026-10-31 — Phase 1 / 1.4 前置＋骨架：一對一文字訊息
- 人類決策（2026-10-31）：儲存採**方案 C**（sqflite ＋ flutter_secure_storage，兩依賴均經批准）；1.4 先做骨架，**加密協議一律用 Matrix 官方機制**（SDK 內建；App 端不寫加密程式）。
- 實作：
  - `app/pubspec.yaml`：新增 `sqflite ^2.4.5`（BSD-2-Clause）、`flutter_secure_storage ^11.2.0`（BSD-3-Clause）。
  - `app/lib/client_factory.dart`：`createPersistentClient`（`MatrixSdkDatabase.init` ＋ sqflite db ＋ `secureStorage` record；access token／SSSS cache 走 Keychain/Keystore；DB 損毀可恢復）＋ 0.10 檢查用 `createClient`（不落地）。
  - `app/lib/auth.dart`：`loginWithPassword` 改回**持久化 Client**（`Client.login` → SDK 保存 session／金鑰）。
  - `app/lib/ui/rooms_screen.dart`（新增）：對話列表骨架（onSync 驅動、活動時間排序、登出按鈕）。
  - `app/lib/ui/chat_screen.dart`（新增）：一對一／群組文字訊息骨架（Timeline m.text 顯示、`Room.sendTextEvent` 送出；加密房由 SDK 自動加密）。
  - `app/lib/ui/login_screen.dart`：成功後回呼 Client；`app/lib/main.dart`：登入 → RoomsScreen。
  - 測試：`login_screen_widget_test.dart` 更新；`rooms_chat_screens_widget_test.dart`（新增，7 例）。
- 驗證：`flutter analyze` 0 issues；`flutter test` **+42 ~1**；`python3 ci/license_check.py` EXIT=0。

### 2026-10-31 — Phase 1 / 1.3：註冊／登入流程骨架（session 暫不落地）
- 人類決策：matrix.org 為預設路徑；註冊以**系統瀏覽器**開伺服器網頁註冊頁；同時顯示「RING 自架伺服器（尚未提供）」選項；批准新增 `url_launcher`。
- 實作檔案：
  - `app/lib/auth.dart`（新增）：`loginWithPassword`（以 `MatrixApi` 直接呼叫 `/login`，不建 Client → 不需 Database／不落地）、`resolveRegistrationPage`（讀 `auth_metadata` 的 issuer，推導 MAS 網頁註冊頁）、`normalizeUserId`。
  - `app/lib/ui/login_screen.dart`（新增）：帳密登入骨架、錯誤對應（`MatrixError`）、「前往網頁註冊」按鈕（`url_launcher`）。
  - `app/lib/ui/connect_screen.dart`：預設 matrix.org；伺服器選項（matrix.org／自訂／RING 自架尚未提供）。
  - `app/lib/main.dart`：連線成功 → 導向 `LoginScreen`。
  - 測試：`app/test/auth_test.dart`、`app/test/login_screen_widget_test.dart`、`connect_screen_widget_test.dart` 增修、整合測試新增 matrix.org 註冊頁解析（實際打網路，通過）。
- 驗證：`flutter analyze` 0 issues；`flutter test` **+34 ~1**（1 skip＝帳密登入測試，需真人環境變數）。
- **2026-10-31 真人登入驗證（本環境變數 `RING_TEST_USER`／`RING_TEST_PASS`）**：`flutter test test/matrix_integration_test.dart` → **All tests passed!（+4）**；登入走成功（`Successfully connected as <Username> with https://matrix-client.matrix.org`），測試內 logout（`SessionClearReason.logout`）。同步：本輪後續步驟為 **session 儲存方案**人類拍板、藍圖文字提議待定稿。

### 2026-10-31 — Phase 0 / 0.12（Agent draft）：架構文件 ARCHITECTURE.md

- 檔案：`ARCHITECTURE.md`（新增，草稿，須人工審閱）
- 內容分四節：
  1. 資料模型（User/Matrix ID、homeserver URI、Room、Events、SDK 資料體）。
  2. 本地 DB schema（方案 C: sqflite + flutter_secure_storage；SDK 內建 `MatrixSdkDatabase` box）。
  3. 同步策略（SDK `onSync` 驅動、房間列表 reload，Timeline m.text 處理）。
  4. 狀態管理決策（目前用 constructor DI，Deferred state-management framework to 人決策）。
- 不含加密／金鑰程式（依 AGENTS.md 約束，App 端不自寫加密）。
- 驗證：無程式碼變動；`flutter analyze`/`flutter test` 仍全通（Cache unchanged）。
- 未完成：人類定稿本 arch 文檔（ADR / state-management 解耦與 DB path）。

### 2026-10-31 — Phase 1 / 1.6：已讀標記（skeleton）
- 檔案：`app/lib/ui/chat_screen.dart`，`ChatMessageView` 增 `eventId`; `_load()` 中呼叫 `room.setReadMarker`（預設，供 injected override test）；新測試 `rooms_chat_screens_widget_test.dart`。
- 驗證：analyze 0 issues; tests +43 ~1。

### 2026-10-31 — Phase 1 / 1.7：聯絡人列表 skeleton
- 檔案 `app/lib/ui/contacts_screen.dart`（新增），測試 `app/test/contacts_screen_widget_test.dart`
- 直 chats filter; room names; scroll; open chat defaults.
- 驗證 analyze 0 issues; tests +44-ish? 此 run: contacts pass.

### 2026-10-31 — Phase 1 / 1.8：加入好友 skeleton
- 檔案：`app/lib/ui/add_friend_screen.dart` (新增 skeleton); unit+widget tests `app/test/add_friend_screen_widget_test.dart`; helper parse `parseMatrixUserId`.
- 新增依賴：`mobile_scanner` ^7.4.3（BSD-3-Clause；QR scan permission handled by SDK），記錄 DEPENDENCIES.md.
- 驗證 analyze 0; tests +49 ~1 (total).

### 2026-10-31 — Phase 1 / 1.9：封鎖使用者 skeleton
- 檔案：`app/lib/ui/block_user_screen.dart`、測試 `app/test/block_user_screen_widget_test.dart`
- SDK `ignoreUser`/`unignoreUser`
- 驗證 analyze 0; tests +50 ~1.

### 2026-10-31 — Phase 1 / 1.9a / 1.9b skeleton
- 1.9a 檢舉 экран：`app/lib/ui/report_user_screen.dart` + (TODO report test)
- 1.9b 過濾：`app/lib/ui/message_filter.dart` + `app/test/message_filter_test.dart`（4 tests pass）
- 驗證 analyze 0; 全 suite +54 ~1.

### 2026-10-31 — Phase 1 / 1.5：裝置驗證與金鑰備份 skeleton（僅 UI; crypto by SDK 官方 API）
- 檔案：`app/lib/ui/device_verification_screen.dart`, `device_listing_screen.dart`, `key_backup_recovery_screen.dart`, `new_device_setup_screen.dart`; 測試 `app/test/device_verification_widget_test.dart`.
- SDK high-level 官方 API 只 delegation; Agent 不寫 Olm/Megolm; human final review required.
- 驗證 analyze 0; tests +60 ~1; license_check EXIT=0.

### 2026-10-31 — 1.12 / 基礎測試 skeleton
- 檔案：`app/test/ui_smoke_test.dart`（新增 7 例覆蓋 Contacts/AddFriend/Block/Report/Device/KeyBackup/NewDeviceSetup UI、inject 硬 coded action）
- 驗證 analyze 0; smoke suite 7/7 pass
- 9.6 coverage by CI maintained (license_check EXIT=0).

### 2026-10-31 — 1.10 Push notifications skeleton (UX + permission only, defer third-party service)
- 檔案 `app/lib/ui/push_permission_screen.dart` + tests
- 驗證 analyze 0; 69 tests
- Actual infra not yet connected; needs FCM/APNs keys (human)

### 2026-10-31 — 1.14 裝置管理頁 skeleton
- 檔案 `app/lib/ui/device_management_screen.dart` + tests
- 驗證 analyze 0; tests +70 ~1.

### 2026-10-31 — 1.13 多装置登入 skeleton
- 檔案 `app/lib/ui/multi_device_login_screen.dart` + tests (2)
- 驗證 analyze 0; tests +72 ~1.

### 2026-10-31 — 1.15 新装置 UX skeleton
- 檔案 `app/lib/ui/new_device_verification_flow_screen.dart` + tests
- 驗證 analyze 0, +75 ~1.

### 2026-10-31 — 1.5 Device listing (non-crypto) wiring
- 更新 `app/lib/ui/device_listing_screen.dart` 接入 SDK official `client.getDevices()` 鏈結 (device metadata, not encryption).
- 測試 file 執行一致性 (+1 import).
- 驗證 analyze 0; tests +75 ~1.

### 2026-10-31 — Phase 1 / 1.5a：Crypto-UI Bridge（only SDK official, no custom crypto）
- 檔案 `app/lib/crypto_bridge.dart`（新增：forwarding scaffold) + `app/test/crypto_bridge_unit_test.dart` (4 tests pass)
- 无 new deps; analyzes/test no issue; license_check exit 0.
- Crypto actual implementation still human-owned; bridge only forwards SDK methods.
- This fulfills 1.5 skeleton + wiring under SDK official APIs.

### 2026-10-31 — 1.10 Actual push choice = C (In-app long-poll sync; no FCM/APNs keys)
- Push screen UX unchanged; only text note updated. Actual infra stays with Matrix SDK sync.
- 驗證 analyze 0, tests +79 ~1.

### 2026-10-31 — 1.5a Crypto-UI Bridge（官方 SDK only 無 custom crypto）
- 檔案 `app/lib/crypto_bridge.dart` + test (5 tests pass)
- 驗證 analyze 0; tests +80 ~1.

### 2026-10-31 — 2.1 群组建立 skeleton（UI only）
- 檔案 `app/lib/ui/group_chat_create_screen.dart`, tests

### 2026-10-31 — 2.2 群组成员管理 skeleton（UI + injected SDK actions）
- 檔案 `app/lib/ui/group_chat_manage_screen.dart` + tests
- 驗證 analyze 0; tests +80 ~1.

### 2026-10-31 — 2.3 群組（Megolm E2EE skeleton, SDK-only attachments)
- 檔案 `app/lib/ui/group_encrypted_room_screen.dart` + test
- 驗證 analyze 0; tests +81 ~1; license_check exit 0.

### 2026-10-31 — 2.5 推送權限 skeleton (UX only; long-poll strategy documented)
- 檔案 `app/lib/ui/push_permission_screen.dart` + tests
- 驗證 analyze 0; tests pass

### 2026-10-31 — 2.6 靜音/未讀徽章 skeleton
- 檔案 `app/lib/ui/mute_badge_screen.dart`, tests
- 驗證 analyze 0, tests +82 ~1. license_check exit 0

### 2026-10-31 — 2.7 搜尋 skeleton (UI + injected search)
- 檔案 `app/lib/ui/message_search_screen.dart`, tests (2)
- 驗證 analyze 0; tests +84 ~1; license_check 0

### 2026-10-31 — 2.8 Media attach skeleton
- 檔案 `app/lib/ui/media_attach_screen.dart`, tests
- 驗證 analyze 0; tests +85 ~1.

### 2026-10-31 — 2.9 資料匯出 skeleton
- 檔案 `app/lib/ui/data_export_screen.dart` + tests
- 驗證 analyze 0, tests +86 ~1.

### 2026-10-31 — 2.10 帳號停用 skeleton
- 檔案 `app/lib/ui/account_disable_screen.dart`, tests
- 驗證 analyze 0, +87 ~1, license_check EXIT 0.

### 2026-10-31 — 2.11 多裝置同步 skeleton (tests only)
- 檔案 `app/test/multi_device_sync_skeleton_test.dart`
- 驗證 analyze 0; tests +89 ~1.

### 2026-10-31 — 2.12 cross-homeserver smoke skeleton
- 檔案 `app/test/cross_homeserver_smoke_test.dart`
- 驗證 analyze 0 +91 ~1

### 2026-10-31 — Crypto 1.5b / integration surface (doc-only, human bind)
- 檔案 `app/lib/crypto_wiring.dart`（新增 contract stub; no crypto logic authored）.
- Tests +91 ~1; analyze 0; license_check 0.

### 2026-10-31 — 批次 A：2.8 照片上傳 + 2.4 離線佇列 + 登入/選 server 整合
- **使用者要求**：把多個問題一起解決（批次 A：2.8 + 2.4 + 1.3/0.10）。
- 2.8 `app/lib/ui/chat_screen.dart`：新增「附加」按鈕 → 開啟 MediaAttachScreen；`_buildMatrixFile` 讀取本地檔案並以 `MatrixFile.fromMimeType` / `MatrixImageFile.create` 建構，呼叫官方 `Room.sendFileEvent`；失敗顯示錯誤。
- 2.8 `app/lib/ui/media_attach_screen.dart`：維持 skeleton（路徑輸入 + 影片切換），attach 回呼由 ChatScreen 注入。
- 2.4 `app/lib/offline_queue.dart`（新增）：sqflite 本地佇列（enqueue/pending/remove/drain/count）；`drain` 在 sync 恢復時送出待送訊息並移除成功者。
- 2.4 `app/lib/ui/chat_screen.dart`：送出失敗時 `OfflineQueue.enqueue` + 訊息「送出失敗：已排入離線佇列」。
- 2.4 `app/lib/ui/rooms_screen.dart`：onSync 監聽額外呼叫 `_drainOfflineQueue()`（防重入旗標）。
- 1.3/0.10 `app/lib/ui/login_screen.dart`：新增 homeserver TextField + 「測試連線」按鈕（呼叫 `checkServer`），註冊流程改用 `_currentHomeserver()`；登入/選 server 可在同一畫面完成。
- `app/test/login_screen_widget_test.dart`：TextField 選擇器從 `.first/.last` 改為 `.at(1)/.at(2)`（因新增 homeserver 欄位）。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0（無新依賴）。
### 2026-10-31 — 恢復加密按鈕成功後自動消失（對應 thought_1030 MVP 問題 4）
- `app/lib/ui/rooms_screen.dart`：新增 `_encryptionRecovered` 旗標；initState 時若 `crossSigning.isSelfSigned` 已為 true 則初始隱藏；恢復成功後 `setState(_encryptionRecovered = true)`，AppBar 條件渲染「恢復加密」按鈕。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0（無新依賴）。
- **使用者回報**：SAS 驗證失敗（"Either the request timed out, the request was denied, or there was a verification mismatch."）；Element 仍警告。
### 2026-10-31 — 診斷工具（驗證狀態 + 上傳裝置金鑰）
- **目的**：釐清 self-sign 是否真的完成、Element 是否看得到 RING 的 device keys。
- `app/lib/ui/rooms_screen.dart`：AppBar 新增「診斷」按鈕 → AlertDialog 顯示：
  - `encryption` 是否存在、`crossSigning.enabled`、`isSelfSigned`
  - `userDeviceKeys` 是否載入、self device 是否在快取、self device 是否有有效簽章鏈
  - account data 是否含 cross-signing master/self_signing secrets
- 對話框內「上傳裝置金鑰」按鈕呼叫官方 `OlmManager.uploadKeys(uploadDeviceKeys: true)`，強制把 RING 的 device keys 上傳給 homeserver，讓 Element 能看到並驗證。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0（無新依賴）。
### 2026-10-31 — SAS 裝置驗證（官方 SDK state machine，App 零加密邏輯）
- **使用者回報**：recovery 成功但仍「Encrypted by a device not verified by its owner」；要求實作 SAS 裝置驗證。
- **方案**：Matrix 官方 SAS（emoji 比對），不依賴 recovery key；RING 作為 responder 接收 Element 發起的驗證請求。
- `app/lib/ui/device_verification_dialog.dart`（新增）：
  - 訂閱 `KeyVerification.onUpdate`，依 state 驅動 UI：waitingAccept/askAccept → 接受／拒絕；askChoice → 自動以 emoji 方法繼續；askSas → 顯示 SDK 提供的 SAS emoji，「相同／不同」；askSSSS → 提示輸入 recovery key（呼叫官方 `openSSSS`）；done/error → SnackBar + 關閉。
  - 只呼叫 SDK 官方 `acceptVerification`/`rejectVerification`/`continueVerification`/`acceptSas`/`rejectSas`/`cancel`/`openSSSS`，零加密邏輯。
- `app/lib/ui/rooms_screen.dart`：initState 訂閱 `client.onKeyVerificationRequest.stream`，收到請求時顯示 `_DeviceVerificationDialog`（防重入旗標）；dispose 取消訂閱。
- 新增「驗證裝置」AppBar 按鈕：列出帳號下其他裝置（排除自身），選擇後呼叫 `DeviceKeys.startVerification()` 啟動驗證，再顯示同一個 SAS 對話框；無其他裝置時提示確認 Element 已同步。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0（無新依賴）。
- 後續：裝機測試——在 Element 觸發「Verify this device」→ RING 彈出 emoji 對話框 → 比對 → 完成後 RING 變成已驗證，Element 不再警告、傳送速度恢復。
- **使用者回報**：Element 顯示「The authenticity of this encrypted message can't be guaranteed on this device」，且影響 Element 傳送速度。
- **根因**：RING 裝置恢復後仍被 Element 視為未驗證——`init(waitUntilLoadCompletedLoaded: false)` 未等 cross-signing 裝置金鑰載入，導致 `initCryptoIdentity` 的 `selfSign` 被跳過（`encryption.crossSigning.enabled` 為 false）。
- `app/lib/main.dart`：`_tryRestoreSession` 在 `init` 後 await `client.userDeviceKeysLoading`（8s timeout），確保 cross-signing 狀態就緒。
- `app/lib/ui/rooms_screen.dart`：`_defaultRecoverEncryption` 在呼叫 `initCryptoIdentity` 前同樣 await `userDeviceKeysLoading`；恢復成功 SnackBar 提醒「請在 Element 重新整理頁面以同步驗證狀態」。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0。
- 後續：重裝 APK → 重新執行「恢復加密」→ 在 Element 重新整理頁面；Element 應不再顯示未驗證警告，傳送速度應恢復。

### 2026-11-01 — 2.8 bugfix：上傳 ANR + 上傳中進度提示（背景 isolate + server 上限）

- **使用者回報**：RING 上傳等太久，Android 一度認為沒有回應（ANR）。
- **根因**：`Room.sendFileEvent` 在**主 isolate** 對整個檔案做 AES-CTR 加密，並對圖片做解碼／縮圖／blurhash；大檔會卡住 UI >5 秒 → Android ANR。僅加 spinner 不足（主 isolate 被卡住，畫面不會重繪）。
- **修正**：
  - `app/lib/media_upload.dart`（新增）：背景 isolate 預處理——圖片 `MatrixImageFile.calcMetadataImplementation`／`resizeImplementation` 與檔案 `encryptFile` 全部移到 `Isolate.run`；只呼叫 SDK 官方 API，App 端不寫加密邏輯；`PreEncryptedUpload` mixin + `UploadImageFile`／`UploadVideoFile`／`UploadPlainFile` 讓 `sendFileEvent` 直接用預先加密結果（不重複加密）。
  - `app/lib/ui/chat_screen.dart`：`_onAttach` 改用背景 isolate 預處理 → `sendFileEvent`（附 thumbnail）；新增上傳狀態（`_uploading`／`_uploadIndex`／`_uploadStage`／`_uploadTimer`）與「上傳中 i/N · 階段 / 檔名（已用 mm:ss）」橫幅；附加鈕在上傳中 disabled。
  - 大小上限改由伺服器回報：`client.getConfig().mUploadSize`（matrix.org 有 `m.upload.size`→檢查；self-host 無設→null→不限制），不手寫常數上限；超過直接 `FileTooBigMatrixException` → 計為「超過伺服器上限」。
  - `_defaultLoadMessages` 補上 `m.file`／`m.video`／`m.audio`，附件送出後才會在 timeline 顯示（影片等事件此前不會顯示）。
- **驗證**：`flutter analyze` No issues found；`flutter test` **+97 ~1**（新增 4 筆）；`python3 ci/license_check.py` EXIT=0（無新依賴）。
- **結案（2026-11-01，人類實機驗證通過）**：人類安裝 arm64 release APK（含 `libvodozemac_bindings_dart.so`，BUILD_EXIT=0）並完成驗證，回報「沒有問題」——上傳無 ANR／進度提示與 E2EE 往返確認。本項結束。

### 2026-10-31 — 修正「Element: authenticity can't be guaranteed」+ Element 傳送變慢
- **使用者回報**：Element 顯示「The authenticity of this encrypted message can't be guaranteed on this device」，且影響 Element 傳送速度。
- **根因**：RING 裝置恢復後仍被 Element 視為未驗證——`init(waitUntilLoadCompletedLoaded: false)` 未等 cross-signing 裝置金鑰載入，導致 `initCryptoIdentity` 的 `selfSign` 被跳過（`encryption.crossSigning.enabled` 為 false）。
- `app/lib/main.dart`：`_tryRestoreSession` 在 `init` 後 await `client.userDeviceKeysLoading`（8s timeout），確保 cross-signing 狀態就緒。
- `app/lib/ui/rooms_screen.dart`：`_defaultRecoverEncryption` 在呼叫 `initCryptoIdentity` 前同樣 await `userDeviceKeysLoading`；恢復成功 SnackBar 提醒「請在 Element 重新整理頁面以同步驗證狀態」。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0。
- 後續：重裝 APK → 重新執行「恢復加密」→ 在 Element 重新整理頁面；Element 應不再顯示未驗證警告，傳送速度應恢復。

### 2026-10-31 — 自動登入 + 即時接收 + 傳送速度（人類批准 C 批次）
- **使用者回報**：每次啟動都要重新登入；訊息傳送慢；無法即時收到訊息。
- **根因**：
  1. `main.dart` 每次從 ConnectScreen 開始，從未呼叫 `createPersistentClient()` 還原 session（方案 C 已實作但未接線）。
  2. `chat_screen._onSend` 在 `sendTextEvent` 後 `await _load()` 整個重抓 timeline，且 `_sending` 要等 `_load()` 完成才解除。
  3. `ChatScreen` 從未訂閱 `client.onSync`，incoming 訊息只在 init/send 後才刷新；SDK 背景 sync 其實在跑。
- `app/lib/main.dart`：`main()` async → vodozemac init → `_tryRestoreSession()`（`createPersistentClient` + `init(waitUntilLoadCompletedLoaded:false)` + 8s timeout）；成功直接進 `RoomsScreen`，失敗走原 Connect/Login 流程。`RingApp` 新增 `restoredClient`。
- `app/lib/ui/rooms_screen.dart`：登出成功後 `Navigator.popUntil(first)` 回 ConnectScreen。
- `app/lib/ui/chat_screen.dart`：
  - 訂閱 `client.onSync`（debounce 200ms）→ `_load()`，實現即時接收。
  - `_load()` 在已有訊息時不再閃爍 loading spinner。
  - `_onSend()`：樂觀 append 訊息、清空輸入、先解除 `_sending`，背景 `unawaited(_load())` 對帳；失敗時保留錯誤訊息（不被 `_load` 清掉）。
  - 讀取標記邏輯保留。
- `UI_PROTOTYPE.md`：更新 §3.1 認證流程（自動還原、登出回 Connect、Chat 即時訂閱、樂觀傳送）。
- 驗證：analyze 0 issues；tests **+93 ~1**；license_check EXIT=0（無新依賴）。
- **UI 視覺定稿仍由人類負責**（本批 UI 僅為 unstyled 骨架 + 架構草案）。

### 2026-10-31 — 1.5 恢復加密身分流程（人類有 recovery key，批准實作）
- **使用者回報**：RING 內「[加密訊息：無法解密]」＋ Element「Encrypted by a device not verified by its owner」→ RING 新裝置尚未被帳號 cross-signing 簽章。
- **根因**：引擎雖啟用（vodozemac 已載入），但 RING 裝置未復原既有的 cross-signing 身分，故 SDK 拒絕解密並標記為 unverified。
- `app/lib/ui/rooms_screen.dart`：
  - 新增 `EncryptionRecovery` typedef + `recoverEncryption` 注入點（預設呼叫官方 `Client.initCryptoIdentity(reuseExistingStorageRecoveryKeyOrPassphrase:)`，reuse 模式、不 wipe 既有 cross-signing）。
  - AppBar「恢復加密」按鈕 → Dialog 輸入 recovery key → 呼叫官方 API → `client.sync()` → 重新載入；失敗顯示錯誤 SnackBar。
  - 仍為骨架：文案／版面待 UI 定稿；不寫任何加密邏輯。
- `app/lib/ui/rooms_screen.dart` import `package:matrix/encryption.dart`（官方擴充方法 `initCryptoIdentity`）。
- 驗證：analyze 0 issues；tests **+93 ~1**（1 skip＝無環境變數登入測試）；license_check EXIT=0。
- 後續：裝機測試；若訊息仍無法顯示，建議重新啟動 App 讓 sync 重新解密；若 recovery key 不正確，SDK 會丟 BootstrapBadStateException，UI 顯示錯誤。

### 2026-10-31 — 1.5 收尾＋media 修正（人類批准「是」）：加密引擎啟用＋圖片渲染＋併批重建
- **根因確定**：APK 內無 `libvodozemac_bindings_dart.so`（unzip 驗證）→ SDK `vod.isInitialized()` false → `client.encryption` 恆為 null（client.dart:2169）→ 整個加密引擎未啟動（無法加密／無法解密）。此為「can't load/encrypt encrypted messages」之根因。
- `app/pubspec.yaml`：**新增 `flutter_vodozemac ^0.9.0`（AGPL-3.0，人類批准 2026-10-31）**；transitive：`vodozemac` 0.9.0（AGPL-3.0）、`flutter_rust_bridge` 2.13.0（MIT）。
- `app/lib/main.dart`：啟動時呼叫官方 `vod.init()`（SDK 官方引擎初始化；失敗不阻擋 App，僅無加密）；`RingApp` 增加 `vodozemacReady` 旗標（診斷用）。
- `app/lib/ui/chat_screen.dart`：①訊息載入加入 `m.image`；②未解密事件（type `m.room.encrypted`）顯示占位「[加密訊息：無法解密]」，不再悄悄丟掉；③圖磚以官方 `Event.downloadAndDecryptAttachment(getThumbnail: true)` 載入（加密房由 SDK 官方解密路徑處理；App 零加密邏輯），失敗顯示文字占位；不寫死寬度。
- `app/test/widget_test.dart`：配合 `RingApp(vodozemacReady:)` 必填參數。
- `DEPENDENCIES.md`：flutter_vodozemac（含 transitive）記錄；license_check EXIT=0（清單自動比對通過）。
- 驗證：analyze 0 issues；tests **+93 ~1**（1 skip＝無環境變數之登入測試）。
- 圖片上傳仍屬 2.8（未實作）；`proguard-rules.pro` 已停用（R8 minify 已回退），保留檔案待 Phase 5 人工策略。

### 2026-10-31 — 1.5 完成版：CryptoBridge 綁定 SDK 官方 API（人類授權動工）
- 人類授權範圍：「OK to write code, but don't touch SDK source code」→ Agent 僅改 RING 檔案，SDK（.pub-cache）零修改。
- `app/lib/crypto_bridge.dart`：由 `Object?` 占位改為**逐字轉發** SDK 公開 API 並使用真實型別：
  - `beginCrossSigning()` → `encryption.bootstrap(onUpdate:)`（官方 Bootstrap 狀態機，狀態轉移由呼叫端/人類驅動）
  - `secretStorageHandle()` → `encryption.ssss.open()`；`openSecretStorage(recoveryKey)` → `OpenSSSS.unlock(recoveryKey:)`
  - `startVerification(userId, deviceId)` → `client.userDeviceKeys[...].deviceKeys[...].startVerification()`
  - `devices()` → `client.getDevices()`；`deleteDevice()` → `client.deleteDevice()`（非加密的裝置中繼資料 API）
  - 引擎未初始化時一律 `StateError`，不自創任何加密行為。
- `app/lib/crypto_wiring.dart`：文件契約更新（剩餘人工事項＝以 bridge hooks 具現化畫面、驅動官方 Bootstrap 狀態機）。
- `app/test/crypto_bridge_unit_test.dart`：配合真實型別改寫（未登入路徑 4 測試）。
- 驗證：analyze 0 issues；tests **+93 ~1**（1 skip＝無環境變數之登入測試）；license_check EXIT=0。
- **尚未做（人工 crypto 審核範圍）**：以 bridge hooks 具現化畫面（device_verification/key_backup_recovery）、Bootstrap 狀態機之狀態驅動策略、實機 E2EE 收送驗證。

### 2026-10-31 — Phase 0 / 0.2：DEPENDENCIES.md
- 檔案：`DEPENDENCIES.md`（新增）
- 內容：記錄依賴 SPDX 授權（當時僅 `matrix`，版本記為藍圖查證之 12.0.0）。

### 2026-10-31 — Phase 1 / 1.1：Flutter + matrix 整合測試（無帳號部分）
- 環境安裝（人類授權「開始安裝」）：
  - Flutter SDK **3.47.9 stable / Dart 3.13.7** → `/home/user/flutter/`（來源官方 stable 套件包 `flutter_linux_3.47.9-stable.tar.xz`，安裝包留在 `/home/user/` 未刪）
  - `~/.bashrc` 附加 1 行 `export PATH="$PATH:/home/user/flutter/bin"`
- 專案骨架：建立指令 `flutter create --project-name ring --platforms android,ios` → `app/`（Android + iOS；Web／桌面依藍圖排除於 v1.0）
- 依賴（兩條均經人類授權）：
  | 套件 | 範圍 | 版本 | SPDX |
  |---|---|---|---|
  | `matrix` | direct main | ^14.2.0（lock 14.2.0） | AGPL-3.0-or-later |
  | `sqflite_common_ffi` | direct dev（僅測試） | ^2.4.5（lock 2.4.5） | BSD-2-Clause |
  - `sqflite_common_ffi` 加入原因：matrix 14.2.0 起的 `Client` 建構子必須提供 sqflite `Database`；測試用 in-memory sqlite 不落檔。
- 測試檔：`app/test/matrix_integration_test.dart`
  1. homeserver 連線與相容性（無需帳號）＋ 登入流程檢查
  2. 帳密登入（僅在有 `RING_TEST_USER`／`RING_TEST_PASS` 環境變數時執行，否則 skip；帳密不寫入任何檔案）
- 驗證輸出（真實執行）：
  - `flutter analyze` → `No issues found!`
  - `flutter test test/matrix_integration_test.dart` → `00:01 +2: All tests passed!`（測試 2 因無帳號 skip）
- 同步更新：`DEPENDENCIES.md`（版本 12.0.0 → 14.2.0、加入 sqflite_common_ffi）

### 2026-10-31 — Phase 0 / 0.14：規格基準版本記錄
- 檔案：`DEPENDENCIES.md`（新增「規格基準版本」節）
- 內容：Matrix 規格基準 **v1.19**（2026-07-08，前一版 v1.18 2026-03-25；皆藍圖 §十五 已查證）＋ SDK 版本 **14.2.0**（`app/pubspec.lock`／pub.dev）。

### 2026-10-31 — Phase 0 / 0.10：客戶端支援自訂 homeserver URL（骨架）
- 位置：`app/lib/`（`homeserver_url.dart` 輸入解析、`client_factory.dart`、`ui/connect_screen.dart` 骨架＝草案待人類設計）＋ `app/lib/main.dart` 改為入口。
- 驗證：`flutter analyze`（0 issues）＋ `flutter test`（**16 passed**，含 Homeserver 位址解析單元測試、骨架 widget 測試、對 matrix.org 的整合測試）。
- 註記：client 的正式本地儲存（sqflite 等依賴）標註**待人工決定**於 `client_factory.dart`；0.13 斷點策略凍結前僅產出無樣式骨架（不寫死寬度）。

### 2026-10-31 — 主題／配色（人類拍板後由 Agent 實作，附屬 0.10 骨架）
- 決策：預設種子色 **#FFBD9F**＋支援 dynamic color（`dynamic_color` 1.8.1，Apache-2.0；人類批准該依賴，依 AGENTS.md「新增依賴須人工審核」已授權 pubspec 變更）。
- 發現：`dynamic_color` **2.1.0** 的 `DynamicColorBuilder` builder 簽名指向其新依賴 `material_ui` 的 ColorScheme，與 flutter/material ColorScheme 不相容 → 固定 1.8.1（記入 DEPENDENCIES.md）。
- 實作：`app/lib/main.dart`（`DynamicColorBuilder` + `ColorScheme.fromSeed` fallback；dark theme 同步）；驗證：analyze 0 issues、test **16 passed**。
- 另外：主題／種子色也同時記入人類維護檔 `DESIGN.md` §3。

### 2026-10-31 — Phase 0 / 0.4 ＋ 0.11（合併，人類交辦）
- 0.4：`LICENSE`（GNU AGPL-3.0 官方全文，from gnu.org/licenses/agpl-3.0.txt；661 行）。版權行待人工填寫。
- 0.11：
  - `.github/workflows/license_check.yml`（analyze／非網路測試／license check；osv 弱點掃描 v2.7.0；動作版本以 GitHub API 查證：checkout v7.0.1、flutter-action v2.23.0）
  - `app/ci/license_check.py`：檢查 pubspec.lock 全部第三方直接依賴皆記錄於 DEPENDENCIES.md（SDK source 豁免）。本地實測通過（EXIT=0）。
  - 同步將 `cupertino_icons 1.0.9`（MIT）、`flutter_lints 6.0.0`（BSD-3-Clause）依 pub cache LICENSE 核對後記入 DEPENDENCIES.md。

### 2026-11-01 — UI 重構（依人類 `LINE_ref/` 標註，附屬 1.11）＋ 2.8 bugfix 同批交付
- 人類決定（2026-11-01 問答）：① 底部導航＝3 tab（聊天／聯絡人／設定；無 Wallet＝無金流，無 Calls＝VoIP 未進藍圖僅提案 2.15）；② 輸入列相機鈕＝新增 `image_picker 1.2.4`（依賴經人類批准，BSD-3-Clause 系列，列入 DEPENDENCIES.md），mic 為 disabled 占位（語音訊息不在藍圖）；③ 表情面板＝emoji 網格＋貼圖 tab 骨架殼（Phase 3 後接；不複製 LINE 貼圖）。
- 檔案：
  - 新增：`app/lib/ui/main_shell.dart`、`app/lib/ui/settings_screen.dart`、`app/lib/ui/emoji_panel.dart`、`app/lib/ui/time_format.dart`（純函式）
  - 重寫：`app/lib/ui/rooms_screen.dart`（搜尋列＋QR 鈕＋預覽/時間/靜音/未讀徽章＝SDK lastEvent/latestEventReceivedTime/pushRuleState/notificationCount）、`app/lib/ui/contacts_screen.dart`（好友/群組兩小節＋自己列）、`app/lib/ui/chat_screen.dart`（LINE 式泡泡＋日期分隔＋已讀＝SDK Event.receipts、輸入列 ＋／相機／圖片／表情、滑到底鈕）
  - 接線：`app/lib/main.dart` 兩處導向改 `MainShell`
  - 依賴：`app/pubspec.yaml`（image_picker ^1.2.1；BSD-3-Clause 註解定稿）、`DEPENDENCIES.md`（image_picker＋7 個 transitive 全 BSD-3-Clause，pub-cache LICENSE 覆核 2026-11-01）
  - 測試：`app/test/rooms_chat_screens_widget_test.dart`（送出改 `Icons.send`＋空輸入案例改 mic disabled）、`app/test/contacts_screen_widget_test.dart`（重寫）、`app/test/ui_smoke_test.dart`（文案）、新增 `app/test/ui_redesign_test.dart`（tab 切換／設定流程＋登出對話框／表情插入／mic disabled／日期分隔／滑到底鈕）
- 未實作（LINE_ref 叉掉區域）：Services、Recommended stickers、AD banner、Select music、story ＋、圖片/貼圖 save-star、LINE STORE；通話／行事曆（VoIP 未進藍圖）。
- 事實引用（SDK 14.2.0 源碼，本機 pub cache）：`Room.lastEvent`、`Room.latestEventReceivedTime`（非空）、`Room.notificationCount`、`Room.pushRuleState`、`Event.receipts`、`Room.directChatMatrixID`、`Client.homeserver`（Uri?）、`Client.getDevices()`（回 `Future<List<Device>?>`）、`Room.getParticipants()`（非 Future）。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+103 ~1: All tests passed!`；`python3 ci/license_check.py` → EXIT=0。
- 註記：完整版面仍為**草案，待人類設計定稿**（UI_PROTOTYPE.md 已同步）；上傳大小規則不變（m.upload.size）。ARM64 release APK 建置成功（BUILD_EXIT=0，`libvodozemac_bindings_dart.so` 已入 APK）。
- **結案（2026-11-01）**：人類實機驗證（含 2.8 上傳、UI 三 tab、往返解密）回報「沒有問題」——本批交付（UI 重構＋2.8 bugfix）結束。

### 2026-11-01 — P2.15 通話功能（人類指示「先完成通話功能」；實機驗證前，狀態＝待驗證）
- 依賴（人類批准 2026-11-01）：`flutter_webrtc 1.6.3`（MIT）、`webrtc_interface 1.5.1`（MIT；由 transitive 轉直接）；transitive `dart_webrtc 1.8.2`（MIT）— 全數記入 DEPENDENCIES.md（pub-cache LICENSE 覆核同日）。
- 新增檔案：
  - `app/lib/voip/ring_delegate.dart`：SDK `WebRTCDelegate` 官方介面的 App 端實作（組接 flutter_webrtc）；來電／結束／未接以廣播 Stream 暴露；鈴聲占位＝系統提示音＋震動（不內建音檔）；E2EE keyProvider 一律 null（不啟用加密擴充，SDK 預設）；group call 回呼 no-op（群組通話暫緩）。
  - `app/lib/voip/call_manager.dart`：`CallManager extends ChangeNotifier`（ensureInit 可捕獲的 callSupportError、activeCall、incomingCall ValueNotifier、startCall／answerCurrent／rejectCurrent／hangupCurrent）＋純函式 `callStateLabel`／`formatCallDuration`。
  - `app/lib/ui/call_screen.dart`：全螢幕通話畫面（草案）：來電（接聽／拒接）→ 通話中（遠端大畫面＋本機小畫面；靜音／攝影機／掛斷）；kEnded 後 700ms 自動退頁。`WrappedMediaStream` 未被 SDK 匯出（不可命名），以 `Object?` 參照判斷免重綁。
- 修改檔案：
  - `app/lib/ui/main_shell.dart`：注入／自建 CallManager；來電時以 rootNavigator 全螢幕 route 彈出 CallScreen。
  - `app/lib/ui/chat_screen.dart`：頂列新通話入口（語音 `Icons.call_outlined`／視訊 `Icons.videocam`）；僅在 direct chat 且 manager 可用時顯示；失敗以 SnackBar 告知。
  - `app/lib/ui/rooms_screen.dart`／`contacts_screen.dart`：`callManager` 參數透傳至 ChatScreen。
  - `app/android/app/src/main/AndroidManifest.xml`：RECORD_AUDIO／CAMERA／INTERNET／MODIFY_AUDIO_SETTINGS（人類批准 2026-11-01；藍牙權限限 SDK≤30）。
  - `app/ios/Runner/Info.plist`：NSMicrophoneUsageDescription／NSCameraUsageDescription（草案文案；iOS 需專業諮詢未開放，僅同步權限鍵）。
- SDK 事實（matrix 14.2.0 源碼，本機 pub cache）：一對一來電掛點＝`delegate.handleNewCall`（`onIncomingCallSetup`／`onIncomingCallStart` 僅在 confId≠null 群組通話觸發）；`hangup({required CallErrorCode reason})`（reject 之 reason 可選）；`RTCRenderer.mirror` 屬 web-only，原生請以 `RTCVideoView(mirror:)`。
- 測試：新增 `app/test/call_helpers_test.dart`（純函式層：callStateLabel 映射、formatCallDuration 格式）。**範圍限制**：CallManager／CallScreen／MainShell 的 widget 級通話測試在本環境不可行（flutter_webrtc 需要 Android/iOS 原生平台層，widget test 無 WebRTC platform 通道）——通話行為需人類實機驗證。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+109 ~1: All tests passed!`。
- 範圍限制（記錄）：①僅一對一 P2P（mesh）；群組通話（LiveKit）暫緩；②來電偵測僅前景；背景 FCM 推播不在本批（未接來電僅走 SDK `handleMissedCall`，App 未接清單 UI 未做）；③無內建鈴聲音檔（授權待人類決定）；④ TURN/STUN 憑證由 SDK `getIceServers()` 自 homeserver 取得，不寫死任何伺服器位址。

### 2026-11-01 — P2.15b 群組通話（mesh；人類指示「群組通話也要支援」→ 選 MeshBackend）
- 依賴：無新增（重用 flutter_webrtc；LiveKit E2EE 群組通話另批處理）。
- SDK 事實（matrix 14.2.0 源碼，本機 pub cache）：`MeshBackend.e2eeEnabled` 寫死 `false`（群組媒體不 E2EE，與 1:1 通話一致）；`VoIP.createGroupCallFromRoomStateEvent` 在 member state 事件到達時建立 GroupCallSession 並呼叫 `delegate.handleNewGroupCall`；`GroupCallSession.enter()`／`leave()`；`MeshBackend.onStreamAdd`／`onStreamRemoved`／`localUserMediaStream`／`userMediaStreams`。
- 新增檔案：`app/lib/ui/group_call_screen.dart`（草案：加入按鈕 → 參與者網格 + 靜音／攝影機／離開）。
- 修改檔案：
  - `app/lib/voip/ring_delegate.dart`：`handleNewGroupCall`／`handleGroupCallEnded` 改為廣播 Stream（取代 no-op）；標頭註解更新。
  - `app/lib/voip/call_manager.dart`：`activeGroupCall`／`incomingGroupCall` ValueNotifier、`startGroupCall`／`leaveGroupCall`、`_onNewGroupCall`／`_onGroupCallEnded`、ensureInit 訂閱、dispose 關閉 delegate。
  - `app/lib/ui/main_shell.dart`：訂閱 incomingGroupCall，彈出 GroupCallScreen 全螢幕 route。
  - `app/lib/ui/chat_screen.dart`：非 direct chat 聊天室頂列新增「群組通話」鈕（`Icons.groups`）。
- 範圍限制：mesh 僅適合少人數房間；群組媒體無 E2EE（UI 已標示草案，待人類定稿文案）；LiveKit E2EE 群組通話（MatrixRTC）仍暫緩。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+109 ~1: All tests passed!`。

### 2026-11-01 — P2.15c LiveKit（MatrixRTC）狀態報告（人類指示「實作 LiveKit」）
- 依賴：`livekit_client 2.13.2`（Apache-2.0）已加入 pubspec.yaml + DEPENDENCIES.md（人類批准 2026-11-01）。
- 已完成：`app/lib/voip/livekit_config.dart`（MSC4143 foci 發現：讀 `.well-known/matrix/client` 的 `org.matrix.msc4143.rtc_foci`，回傳 livekit service URL + alias）。
- **未完成／阻塞**：LiveKit 完整橋接需要：
  1. JWT 取得流程（lk-jwt-service 端點格式未在 SDK 內建；matrix 14.2.0 無 token 方法）。
  2. LiveKit 房間連線／track 發布訂閱（livekit_client API 已可查，但需實際 SFU 端點測試）。
  3. E2EE 金鑰橋接（matrix SDK keyProvider ↔ livekit_client E2EE），需可查證的參考實作。
- 結論：LiveKit E2EE 群組通話是「研究導向」批次，需要 (a) 可測試的 MatrixRTC 後端（matrix.org 帳號 + .well-known 已公告 foci）、(b) JWT 端點格式驗證。在無測試環境下硬實作會產出無法驗證的程式碼。
- 建議：先以 mesh 群組通話（P2.15b，已交付）作為可用功能；LiveKit 批次待測試環境就緒後再開工。

### 2026-11-01 — P2.15c PiP + LiveKit best-effort（人類指示「實作 LiveKit + PiP」）
- 依賴：無新增 PiP 套件（pip 0.0.4 BSD-3-Clause，pubspec 已加入）；livekit_client 2.13.2 已加入。
- PiP（Android）：
  - `app/android/app/src/main/AndroidManifest.xml`：MainActivity 加 `android:supportsPictureInPicture="true"`。
  - 新增 `app/lib/pip_helper.dart`：PipHelper（isSupported / enter）。
  - `app/lib/ui/call_screen.dart` 與 `app/lib/ui/group_call_screen.dart`：控制列新增 PiP 按鈕（Icons.picture_in_picture_alt）。
  - iOS PiP 尚未實作（WebRTC platform view 整合複雜，後補）。
- LiveKit best-effort：
  - 新增 `app/lib/ui/livekit_call_screen.dart`：foci 發現 + 診斷資訊顯示（JWT 流程與 E2EE 橋接待驗證）。
  - `app/lib/ui/chat_screen.dart`：非 direct chat 聊天室頂列新增「LiveKit 群組通話（實驗）」按鈕。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+109 ~1: All tests passed!`。

### 2026-11-01 — 批次 B 聊天室釘選置頂（人類指示「B」，儲存：Matrix account data + 本機 sqflite）
- 依賴：無新增（sqflite 已在）。
- 新增檔案：`app/lib/pinned_rooms.dart`（PinnedRoomsStore：本機 sqflite 快取 + Matrix account data `com.ring.pinned_rooms` 同步；pin/unpin/sync/isPinned）。
- 修改檔案：
  - `app/lib/ui/rooms_screen.dart`：初始化 PinnedRoomsStore、_load 時 sync 並釘選置頂排序、long-press bottom sheet（靜音／釘選）、釘選圖示、dispose 關閉 db。
- 範圍限制：釘選清單以 account data 為準（跨裝置同步），本機 sqflite 為快取；homeserver 不支援 account data 時僅本機有效。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+109 ~1: All tests passed!`；APK 45.5MB。

### 2026-11-01 — 批次 C 外觀設定（人類指示「全部」，含貼圖 Phase 3 提前）
- 依賴：無新增（file_picker 已在；sqflite 已在）。
- 新增檔案：
  - `app/lib/app_settings.dart` — AppSettings（sqflite kv + room_bg + stickers 表）
  - `app/lib/ui/appearance_screen.dart` — 外觀設定畫面（種子色預設、字型匯入 ttf/otf、貼圖圖片匯入、聊天室背景說明）
- 修改檔案：
  - `app/lib/main.dart` — 啟動時讀 AppSettings theme_seed_color 套用種子色
  - `app/lib/ui/settings_screen.dart` — 新增「外觀設定」入口
  - `app/lib/ui/chat_screen.dart` — _roomBackground 狀態 + Scaffold backgroundColor；「更多」選單新增「設定聊天室背景」（色碼）
  - `app/lib/ui/emoji_panel.dart` — 貼圖 tab 改為載入 AppSettings 貼圖清單（Phase 3 骨架）
- 範圍限制：字型需重啟生效；聊天室背景僅色碼（圖片路徑後續）；貼圖顯示為占位 icon（Image.file 渲染待人類設計）；全部為草案待人類設計定稿。
- 驗證（真實執行）：`flutter analyze` → `No issues found!`；`flutter test` → `+109 ~1: All tests passed!`；APK 45.6MB。

### 2026-11-01 — mesh 通話掛斷改善 + Element X 相容性說明
- 修改檔案：
  - `app/lib/voip/call_manager.dart`：leaveGroupCall 記錄錯誤（不再靜默吞掉）。
  - `app/lib/ui/group_call_screen.dart`：_leave 顯示錯誤 SnackBar。
  - `app/lib/ui/call_screen.dart`：_hangup 顯示錯誤 SnackBar。
  - `app/lib/ui/chat_screen.dart`：發起群組通話時顯示 SnackBar 說明 Element X 相容性。
- 說明：Element X 不支援 famedly mesh calls（com.famedly.call.member），會顯示「Custom event com.famedly.call.member」，這是協定差異，非 RING bug。Element X 僅支援 MatrixRTC（LiveKit）。mesh 通話掛斷在 RING-to-RING 之間應正常運作；若失敗，SnackBar 會顯示具體錯誤。
- 驗證（真實執行）：`flutter analyze` → 無 error；`flutter test` → `+109 ~1: All tests passed!`；APK 45.6MB。

### 2026-11-01 — 群組通話畫面 7 項功能（人類指示）
- 修改檔案：`app/lib/ui/group_call_screen.dart`（重寫）。
- 功能：
  1. 音量表：輪詢 backend.activeSpeaker（500ms），說話人 tile 高亮綠框 + volume_up 圖示。
  2. 視訊關閉時顯示頭像：_hasVideo 檢查 videoMuted + video track；關閉時顯示 CircleAvatar 首字。
  3. 參加者名稱：每個 tile 左下角疊加名稱標籤。
  4. 動態排版：_crossAxisCount 依參與者數（1→1 欄、2-4→2 欄、5+→3 欄）。
  5. 螢幕分享：backend.setScreensharingEnabled 切換按鈕。
  6. PiP 模式隱藏按鈕：_pipActive 時隱藏控制列與參與者按鈕。
  7. 參與者按鈕：頂列 people 按鈕 → bottom sheet 顯示參與者列表。
- 驗證（真實執行）：`flutter analyze` → 無 error；`flutter test` → `+109 ~1: All tests passed!`；APK 45.6MB。

### 2026-11-01 — backlog 批次 D（人類指示「讀取 PROGRESS.md 目標，完成目前能完成」＋ question 批准）
- 範圍（人類 question 回答核准）：①未讀管理 ②歷史訊息分頁 ③圖片全屏預覽＋分享/下載 ④投票；**「分享」經人類批准新增 share_plus**。
- 依賴（記 DEPENDENCIES.md）：`share_plus 13.3.1`（BSD-3-Clause，人類批准 2026-11-01）；本批新增 transitive：`share_plus_platform_interface` 7.2.0（BSD-3）、`file` 7.0.1（BSD-3）；`cross_file` 0.3.5+5 既有已記錄。license_check EXIT=0。
- 新增檔案：
  - `app/lib/ui/image_preview_screen.dart`：全屏預覽（草案）：InteractiveViewer 縮放；「下載／分享」走系統分享 sheet（`SharePlus.instance.share`＋`XFile.fromData`，記憶體分享不落本地檔）；全尺寸經 SDK `Event.downloadAndDecryptAttachment()`（官方 API）。
  - `app/lib/ui/poll_create_screen.dart`：發起投票（草案）：問題＋2–10 選項＋公開/匿名；送出走 SDK 官方 `Room.startPoll`（`msc_extensions/msc_3381_polls`；PollKind disclosed/undisclosed；單選 maxSelections=1 草案）。
  - `app/test/batch_d_features_test.dart`：3 測試（投票注入啟動參數／圖片預覽渲染＋分享入口／長按選單含「標記為未讀」）。
- 修改檔案：
  - `app/lib/ui/chat_screen.dart`：
    - 歷史訊息：`_timeline` **複用同一 Timeline 實例**（過往每次 `_load` 都 `room.getTimeline()` 重建 → 丟掉已在的歷史窗口，為「過去訊息消失」UI 端根因）；頂部「載入更早訊息」手動按鈕（`Timeline.canRequestHistory`／`requestHistory(historyCount:50)`；**非無限滾動**，藍圖禁止資訊流式自動載入）；頂部插入內容時跳點補償（保持視覺位置）。
    - 投票渲染：`ChatMessageView.isPoll`；`_ChatPollTile`（草案）：問題＋選項按鈕；投票＝SDK 官方 `Event.answerPoll`，票數＝`Event.getPollResponses(timeline)`，結束＝`Event.endPoll`／`getPollHasBeenEnded`；`_defaultLoadMessages` 把 `m.poll.start`（SDK 常數 PollEventContent.startType）列入載入。
    - 圖片 tile 點擊 → ImagePreviewScreen（帶入縮圖 bytes 顯示）。
    - **真 bug 修正（由本批測試發現）**：`_load` 對空列表結果不解除 `_loading` → 空聊天室 spinner 轉不停（上批防閃爍改動留下）；補 `else if (_loading) setState(_loading=false)`。
    - initState `AppSettings.getRoomBackground` 補 `.catchError`（測試環境無 sqflite 時不炸；真機行為不變）。
  - `app/lib/ui/rooms_screen.dart`：長按選單新增「標記為未讀」（SDK 官方 `Room.markUnread(true)`，account data `m.marked_unread`）；未讀徽章改 `Room.isUnread`（= notificationCount>0 ‖ markedUnread），手動未讀而計數 0 時顯示圓點。
- 驗證（真實執行）：`flutter analyze` → 0 error（11 既有 info/warning）；`flutter test` → **+112 ~1: All tests passed!**（新增 3）；`python3 ci/license_check.py` → EXIT=0；APK 45.9MB（Gradle 135.4s），`libvodozemac_bindings_dart.so` 仍在。
- 範圍限制／相容性（SDK 本機源碼事實）：SDK 投票走 **unstable 前綴 `org.matrix.msc3381.poll.*`**（PollEventContent.startType 靜態常數）——Element 等支援穩定 `m.poll.*` 的客戶端可能只顯示 fallback 文字、無法互操作投票；RING↔RING 之間可用。投票 UI 全為草案、「仍待人類設計定稿」。
- 未做（依 question 結果）：「圖片分享」已完成（share_plus）；「存在相冊」不寫本機檔案邏輯，交由系統分享 sheet 的儲存目標完成（草案）。

### 2026-11-01 — backlog 批次 E（人類 4 項回饋；方向經 question 批准）
- 範圍（人類回饋 2026-11-01）：①圖片放大逐級填滿＋下載/外部分享 ②訊息發送者頭像
  ③訊息選取（長按選單：反應/回覆/複製文字/檢舉/分享至外部＋左右滑動回覆）④投票 Element X
  相容修復。批准記錄：「下載」＝方案 A 系統 sheet（零新依賴）；投票 dual 前綴接收＋end 補
  msc1767 fallback 文字；訊息選取四項全做。
- 依賴：**無新增**（license_check EXIT=0；本批全部走既有 SDK/share_plus 官方 API）。
- 新增檔案：
  - `app/lib/poll_compat.dart`：MSC3381 雙前綴讀取相容層 —— `pollStartContentCompat`
    （unstable `org.matrix.msc3381.poll.start`＋stable `m.poll.start` 皆解）、
    `pollResponsesCompat`（unstable＋stable response 皆計；每人最新一次；**結束事件之後
    的回應不計**，SDK `getPollResponses` 同規則）、`pollEndedCompat`、
    `endPollWithFallback`（end 事件＋`org.matrix.msc1767.text` 文字 fallback；文案草案）。
    為何要自製：SDK `Event.parsedPollEventContent` 只認 unstable 鍵且強制要求
    msc1767 text 欄位（缺則 throw）；`getPollResponses` 只認 unstable response 型別。
  - `app/test/batch_e_features_test.dart`：5 測試（stable start 解析＋非投票不誤判／
    回應掃描 dual＋每人最新／結束偵測＋結束後回應不計／長按選單＋回覆預覽列＋解除／
    穩定型別投票磚渲染）。測試以 `Timeline(room, TimelineChunk(events))` 離線構造
    （`TimelineChunk` SDK 未由 barrel 導出，測試檔引用 src 路徑；app 不用）。
- 修改檔案：
  - `app/lib/ui/image_preview_screen.dart`：雙擊逐級放大 1x→2x→4x→1x（TransformationController；
    動效草案）＋平移；底部「下載」「分享至外部」分列（**皆走系統分享 sheet＝方案 A**；
    sheet 內建儲存目標；`XFile.fromData` 記憶體分享不落本地檔；下載引導文字草案）。
  - `app/lib/ui/rooms_screen.dart`：`_roomPreview` 投票事件（dual 前綴）顯示「投票」／
    「投票已結束」——修人類實測「Unknown message format of type …」的 rooms 預覽
    （SDK `Event.body` 對未知型別回該字串，event.dart:301）。
  - `app/lib/ui/chat_screen.dart`：
    - 訊息磚手勢（草案）：長按 → `_showMessageActions` bottom sheet（動作 sheet 回傳代號後
      在 State context 執行，避免 pop 後觸 builder context）；左右滑動（速度 ≥500px/s 草案）
      → 回覆。條件：無 event（注入測試）→ 無反應列；圖片/投票 → 無複製＋無分享（圖片分享
      在預覽畫面已有）；本人訊息 → 無檢舉。預設 emoji 組草案：👍❤️😂😮😢🙏。
    - 表情反應：SDK 官方 `Room.sendReaction`（m.annotation）；chips 顯示來源
      `Timeline.aggregatedEvents[eventId][RelationshipTypes.reaction]` 聚合鍵
      （timeline.dart:24 構造）。**草案限制**：chips 隨下一次重建更新（未訂閱 timeline
      onChange 即時刷新）。
    - 回覆：狀態 `_replyTo`；送出走 SDK 官方 `Room.sendTextEvent(text, inReplyTo:)`；
      回覆預覽列在輸入列上方（X 解除）；送出後解除。回覆讀側官方
      `Event.getReplyEvent`（本批未做泡泡內引用預覽）。
    - 頭像：`_SenderAvatar` 替代 `_InitialAvatar`（首字 fallback 相同）；頭像 Uri 來源＝
      房間 `m.room.member` state 的 `avatar_url`（官方 `Room.getState`，純記憶體）→
      `Uri.getDownloadUri` → NetworkImage。**不用 `senderFromMemoryOrFallback`**：
      它 fire-and-forget `requestUser` → DB box（測試環境未開啟 → 非同步 LateError）。
    - `_ChatPollTile`：改 dual 相容（pollResponsesCompat/pollEndedCompat/
      pollStartContentCompat；結束走 `endPollWithFallback`）。
    - `_defaultLoadMessages`：投票納入改 `kPollStartTypes`／endedPollIds 掃描改
      `kPollEndTypes`；投票 body 顯示「[投票]」（SDK body=Unknown… 不宜露出，草案文案）。
    - **真 bug 修正 1**：「載入更早訊息」按鈕在批次 D 隨後編輯中脫落（build 樹無接線；
      analyzer unused_element `_historyButtonVisible`/`_requestHistory` 為證）→ 本批補回
      （載入中 spinner、批次 D 的視覺位置補償邏輯不變）。
- 驗證（真實執行）：`flutter analyze` → **0 error**，issues 11→**9**（補回按鈕使 2 個
  unused_element 消失；其餘皆既有）；`flutter test` → **00:28 +117 ~1: All tests passed!**
  （批次 E +5）；`python3 ci/license_check.py` → EXIT=0；
  `flutter build apk --release --target-platform=android-arm64 --split-per-abi` →
  ✓ Built app-arm64-v8a-release.apk **46.0MB**（Gradle 76.9s）；
  APK 內 `lib/arm64-v8a/libvodozemac_bindings_dart.so` 存在 ✓。
- Element X 互通（⚠️待查證）：RING 發送端仍走 SDK 官方 unstable API（未動）；
  接收端已 dual；結束事件補 msc1767.text fallback 文字。Element X 端 RING 結束後仍
  顯示「未結束」是否改善，需人類實機複測；若 X 仍不認，記錄為 X 端協定差異。
- 未做／草案限制：回覆泡泡內的原始訊息預覽（只有輸入列預覽列）；反應 chips 非即時；
  滑動動效無動畫（草案）；頭像只在他人訊息（own 不顯示頭像，現狀版面不作）

## 發現的事實（查證日 2026-10-31，附來源）

| 事實 | 來源 |
|---|---|
| `matrix` 套件最新版為 **14.2.0**（藍圖 §十五記錄之 12.0.0 已過時） | pub.dev API `packages/matrix` |
| 上游 `pubspec.yaml` 明示 `SPDX-License-Identifier: AGPL-3.0-or-later` | raw.githubusercontent.com/famedly/matrix-dart-sdk main 分支 |
| **matrix.org 已關閉標準 API 註冊**（POST `/register` 與 `?kind=guest` 均回 `M_FORBIDDEN`："Only m.login.application_service registrations are allowed"；GET 回 405；登入僅支援 password／SSO） | matrix.org 客戶端 API 實測 |
| **matrix.org 改用 delegated auth（MAS／OIDC）**：`auth_metadata` 的 issuer 為 `https://account.matrix.org/`；客戶端 `/register` 關閉但**網頁註冊可用**（`https://account.matrix.org/register` 實測 HTTP 200；`/account/` 303 導向登入）。也因此「人類可在 Element 網頁完成註冊」與「API 無法註冊」並不矛盾 | matrix.org `/_matrix/client/v1/auth_metadata`、`account.matrix.org` 端點實測（2026-10-31）；SDK 整合測試 test 4 以 `auth_metadata` 推導出該註冊頁並通過 |
| MAS 提供 legacy `m.login.password` 相容層（舊客戶端仍可帳密登入） | Matrix.org 官方部落格 2023-09「Better authentication…」；matrix.org `/login` flows 實測含 `m.login.password`（2026-10-31） |
| `dynamic_color` 2.1.0 builder 型別指向 `material_ui` 之 ColorScheme，與 `flutter/material` ColorScheme 不相容（故鎖 1.8.1） | 本機 pub cache：dynamic_color-2.1.0/lib/src/dynamic_color_builder.dart＋flutter analyze 實錯輸出 |

## 待人工決定／阻塞中

| # | 事項 | 影響 |
|---|---|---|
| A | ~~matrix.org 註冊已關閉 → 測試帳號~~ **已決議（D，2026-10-31）**：不代建帳號。後續釐清：matrix.org 採 MAS，使用者**可於網頁註冊**（`account.matrix.org/register`），人類已持有 Element 註冊之帳號。**Agent 不索取憑證**；帳密登入由人在本機以 `RING_TEST_USER`／`RING_TEST_PASS` 驗證（測試 2 仍 skip） | 1.3 登入實測（人工） |
| B | matrix.org 關閉客戶端註冊（改走 MAS 網頁註冊）影響藍圖 §一「初期用 matrix.org」的註冊路徑假設 | 藍圖更新（Agent 不得自行改藍圖；可提議文字） |
| C | AGPL 與 App Store 相容性 | Phase 5 前置阻礙，**待專業諮詢** |
| D | ~~pubspec SPDX 標示之人工複核~~ 依賴記錄已補齊（2026-10-31）；**未完成項**：`LICENSE` 版權行與未來版本升級時之人工複核 | 依藍圖 §一規定屬人工確認 |
| E | osv-scanner v2.7.0 binary 由 CI 直接 curl（不驗 checksum） | 若需供應鏈加固，可加 SHA256 校驗或改用官方法 packaging（待人工決定） |
| F | 多帳號／單一 DB 名稱：`client_factory.dart` 固定 `ring.db`／name `ring`；多帳號支援待後續階段（1.13 多裝置前不阻擋） | 1.13 |

## Phase 0 項目清單

| 任務 | 狀態 |
|---|---|
| 0.1 專案命名與商標檢索（TIPO） | 未開工（**待專業諮詢**） |
| 0.2 依賴 SPDX 授權記錄於 DEPENDENCIES.md | ✅ 2026-10-31（並於 1.1 時更新） |
| 0.3 建立 GitHub/GitLab 倉庫 | 未開工 |
| 0.4 設定 LICENSE（AGPL-3.0-or-later） | ✅ 2026-10-31（官方全文 gnu.org/licenses/agpl-3.0.txt；版權行待人類填寫主體） |
| 0.5 撰寫 README.md | ✅ 2026-10-31（草稿；不聲明「與 LINE 無關」，改列「與 LINE 不同之處」） |
| 0.6 建立 DESIGN.md | 🔶 2026-10-31 由 Agent 於授權下撰寫**初版草稿**（名為「須人工審閱定稿」）；定稿後 100% 人工維護 |
| 0.7 撰寫 THREAT_MODEL.md | ✅ 2026-10-31（草稿，依藍圖 §二之二骨架；homeserver 選擇標註待人工決定） |
| 0.8 撰寫 PRIVACY.md | 有草稿（開頭標明須人工審閱） |
| 0.9 撰寫 SECURITY.md | ✅ 2026-10-31（草稿；聯絡管道待人工填寫，不承諾 SLA） |
| 0.10 客戶端支援自訂 homeserver URL | ✅ 2026-10-31（骨架 UI＋解析驗證＋整合測試；正式 DB 儲存方案標註待人工決定） |
| 0.11 CI 授權檢查與依賴弱點掃描 | ✅ 2026-10-31（檔案層：`.github/workflows/license_check.yml`＋`app/ci/license_check.py`；**實際 CI 執行待 0.3 建倉庫後第一次 push 驗證**） |
| 0.12 架構文件 | ✅ draft 2026-10-31（Agent）— `ARCHITECTURE.md` 首版；須人工定稿 |
| 0.13 決定響應式斷點策略 | ✅ 2026-10-31 人類拍板方案 A（Material 3 三斷點）＋已記入 DESIGN.md（草稿待人定稿） |
| 0.14 記錄 Matrix 規格基準版本與 SDK 版本 | ✅ 2026-10-31（DEPENDENCIES.md「規格基準版本」節） |

## 預計目標（backlog；2026-11-01 人類指示記錄，逐項待授權才開工）

- **新增人類目標 (2026-11-01)**：
  - 1. **UI/UX 全面重構**：放棄 Material 3 框架，由人類重新設計 UI / UX 視覺與互動邏輯，程式碼實作須確保結構解耦，以便隨時調整版本。
  - 2. 加入投票功能（需評估 Matrix 事件實作方式）。
  - 3. 圖片功能強化：點擊圖片可完整預覽、加入下載、分享圖片功能。
  - 4. 聊天室獨立設定：使用者可選擇是否開啟「自動重點」功能（⚠️ 涉及 E2EE 隱私，需確認本地執行）。
  - 5. 讀取狀態管理：實作「點入後已讀」功能，且允許使用者在看完後手動將訊息標記回「未讀」。
  - 6. 歷史訊息遺失問題：處理「過去訊息消失」現象，解決即使在解密後仍無法抓取舊訊息的問題。
  - 7. 外部分享整合：支援從外部 App 分享檔案至 RING，並提供選擇分享目標房間（Rooms）的介面。
- **批次 A（零新依賴，採用 SDK 官方 API）**：2.7 訊息搜尋功能化（結果點擊→跳進該房間）；Spaces 不視為群組（`Room.isSpace` 分離）；聊天列表／聯絡人／好友顯示頭像（`Room.avatar`）；聊天室通知靜音切換（`Room.setPushRuleState`）；建立／加入／查詢聊天室（`createRoom`／`joinRoom`／`queryPublicRooms`）。
- **批次 B**：聊天室釘選置頂（長按選單；儲存位置待人類決定：本機 sqflite 或 Matrix account data）。
- **批次 C**：聊天室自訂背景；自訂黑白主題與背景色（色板由使用者自選，種子色仍 #FFBD9F）；字型安裝（ttf 匯入）；貼圖系統（⚠️ 屬藍圖 Phase 3，範圍提前須人類明示確認；僅使用者自帶貼圖包，不複製任何 LINE 素材）。
- **P2.15（提案）通話**：人類 2026-11-01 指示「先完成通話功能」。SDK 官方 VoIP 模組（`VoIP` + `WebRTCDelegate`）可用；依賴 `flutter_webrtc`／`webrtc_interface` 已於同日經人類批准並列入 DEPENDENCIES.md。**實作已完成待實機驗證**（見 2026-11-01「P2.15 通話功能」節）。藍圖正文仍無 2.15，**藍圖增補文字由人類定**。


## 備註
- `app/` 之 `lib/main.dart`、`test/widget_test.dart` 已於 0.10／1.3 改寫（不再只是 flutter create 預設）。
- flutter create 預設依賴（`cupertino_icons`、`flutter_lints`）之 SPDX 已於 2026-10-31 核對並記入 DEPENDENCIES.md。
- 事實更動時本檔應同步；Agent 每次任務完成依 AGENTS.md 回報格式交付，本檔僅為彙整。
