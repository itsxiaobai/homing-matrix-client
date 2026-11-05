# 已知問題

- [x] 自訂貼圖無法使用（已接線 m.sticker 收發/渲染，未實機驗證）
- [x] 好友邀請無法發送＆接收（已改 startDirectChat，待測試）
- [x] 好友掃碼沒有對應 QR Code 顯示功能
- [x] 官方裝置管理連結
- [x] 檔案開啟（fallback share_plus；另補 mimetype→副檔名，解決無副檔名附件找不到 App，待實機確認）
- [x] 沒有收回 / 刪除功能
- [ ] 表情 reaction 取消（根因＝聚合只含目前 chunk；改用官方 fetchAggregatedEvents + sendReaction 回傳 id 記憶，待實機確認）（失敗，但 Element X 官方沒此問題，可能不是重新抓取問題）
- [x] Spaces 仍被視為聊天室，應顯示所有可用 rooms
- [x] 部份過去訊息沒被讀取，且沒有載入更早訊息按鈕，改成只要滑動到更先前訊息，自動抓取先前訊息
- [x] 標準字型：已存舊字級值一次性下移一檔（text_scale_migrated 戳記防重複位移），需人類實機確認
- [x] 聯絡人頭像（direct chat 用 getState(RoomMember) 讀 avatar_url，避免 db LateError）
- [x] 連結到官方裝置管理頁
- [x] 公開聊天室提供搜尋功能
- [x] 首頁中「搜尋對話」應改為「搜尋聊天室」，否則容易混淆
- [x] 通話時無法切換鏡頭
- [x] 無法更換個人頭像（根因＝無頭像時 fallback 分支沒有相機按鈕；fallback 也統一提供更換入口，待實機確認）
- [x] 螢幕分享閃退（根因＝未取得 MediaProjection 同意即啟動型別服務；改官方 Helper.requestCapturePermission 同意後再啟動＋Service try/catch，需 Android 15 實機驗證）
- [x] QR Code 顏色（QrImageView eyeStyle/dataModuleStyle 依主題亮度自動對比）
- [x] 分享檔案（圖片/貼圖/附件走 SharePlus.share(files:)）
- [x] 已讀標記＋「顯示有新訊息但讀不到先前訊息」（新根因＝本地訊息過少時 ListView 無捲動高度 → onScroll 不觸發；沿用 Room.lastEvent 目標/成功寫 guard；新增進房訊息<20 筆時主動補抓一次＋prev_batch null 時以官方 /context API 重建 timeline，待實機確認）
- [x] 自動到底按鈕（根因＝lazy ListView maxScrollExtent 估估值；改逐 frame 補跳至貼底，待實機確認）
- [x] 過去訊息（根因＝四類事件各自 reverse 串接時序錯亂＋單輪 requestHistory 停手；改單一過濾保序＋連續載 4 輪×100，待實機確認）
- [ ] 開放創作者設計主題（預設聊天室背景、圖標設計、主題色）（只有新增自訂主題色並非開放設計，是整個軟體的背景、顏色、字型、其他裝飾都能套用主題設計，可能會類似貼圖設計做 zip 檔）
- [x] 聊天頁釘選聊天室應出現在最上方，而不是留在原地（根因＝排序只跑在 changed 分支，pin 從不重排；改 _sortRooms 統一入口＋pin 後立即重排，待實機確認）
- [x] 通話時分享螢幕視窗不一定每次都能自動調整畫面（根因＝tile 用 Cover 裁切＋觀看端本地 share flag 不成立掉進小格；改 Contain＋任一分享串流即大畫面，待實機確認）
- [ ] 沒有權限發送訊息的 rooms 不應該出現傳送訊息功能
- [ ] 無法取消釘選、未讀聊天室無法手動已讀

---

Issues:

- [ ] 對話滑到底時會自動跳到最上層
- [ ] 頭像增加移除功能
- [ ] 增加隱藏 / 刪除對話功能
- [ ] 投票功能自己也要能按（參考 Element X 設計）
- [ ] 私人聊天室無法顯示使用者名稱
- [ ] 軟體重新開啟時要求重新登入（但前一次已經登入），需要再重開（bug or 開發模式 cache?）

Suggestions:

- [ ] 第一次登入時自動上傳裝置金鑰
- [ ] 驗證裝置、診斷功能放在進階設定選項
- [ ] RING 註冊完成應自動跳回登入頁，並在開始前提醒使用者需要保管好帳號密碼與 recovery key
- [ ] 主題色應要能即時改變
- [ ] 通知功能支援
- [ ] 支援通話放音裝置調整（參考 Discord）
- [ ] 訊息支援草稿功能
- [ ] 通話功能應顯示在聊天室中
- [ ] 多語言支援
- [ ] 修改軟體 icon（/design/drawing_icon.svg or drawing_icon_update.png）
- [ ] 新增草稿功能（未發訊息）
- [ ] CLI 模式
