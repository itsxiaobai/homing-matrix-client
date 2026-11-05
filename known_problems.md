# 已知問題

- [x] 自訂貼圖無法使用（已接線 m.sticker 收發/渲染，未實機驗證）
- [x] 好友邀請無法發送＆接收（已改 startDirectChat，待測試）
- [x] 好友掃碼沒有對應 QR Code 顯示功能
- [x] 官方裝置管理連結
- [x] 檔案開啟（fallback share_plus；另補 mimetype→副檔名，解決無副檔名附件找不到 App，待實機確認）
- [x] 沒有收回 / 刪除功能
- [x] 表情 reaction 取消（第三輪根因＝SDK `Timeline.addAggregatedEvent` 建構時回填聚合**不過濾 redacted** → DB 殘留的已收回 reaction 讓 chips 永遠顯示自己的反應／取消被打成 M_NOT_FOUND 洗版提示；改 `_reactionsOf` 以官方 `Event.redacted` 過濾＋redact 之 M_NOT_FOUND 視為已取消生效，待實機確認）（第四輪根因＝SDK 收回事件只在「目標＝room.lastEvent」（client.dart L3184-3188）或「目標仍在目前 timeline chunk」（timeline.dart L688-708 `_findEvent` 找不到即跳過、聚合樹**不清除**）兩種情況標記目標；自己的 reaction 幾乎總是早於本 chunk → 官方收回已生效但聚合殘留未標記物件 → `Event.redacted` 永不成立。修正：官方收回成功／M_NOT_FOUND 後以 session 內抑制清單 `_cancelledReactions` 在 `_reactionsOf` 吞掉自己那筆（count−1、不顯示自己已反應），重送同 emoji 即解除；**已知限制：跨 session 的 DB 殘留（重開 App 後）本輪仍未處理**，待人類實測再決定是否 kv 持久化，待實機確認）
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
- [x] 沒有權限發送訊息的 rooms 不應該出現傳送訊息功能（SDK 官方 `Room.canSendDefaultMessages`：power levels＋membership＋加密判斷；無權限時不渲染輸入列改只讀提示，待實機確認）
- [x] 無法取消釘選、未讀聊天室無法手動已讀（取消釘選根因＝`_writeRemote` 失敗被靜默吞掉後下一輪 sync 聯集合併「復活」釘選；改 pinned_rooms.db v2 加 `unpinned` tombstone 表；已讀＝長按選單新增「標記為已讀」走官方 `setReadMarker`＋`markUnread(false)`，待實機確認）

---

Issues:

- [x] 對話滑到底時會自動跳到最上層（第四輪根因（人類重現：進房即跳頂＋滑到底被拉回頂部重抓舊訊息）＝舊→新列表「底＝高 offset」全靠估算 extent／補跳／clamp；改 Flutter 官方聊天室標準 ListView(reverse: true)：offset 0＝最新，進房零跳轉、歷史插入不動視覺位置、逐 frame 補跳／offset 補償全數移除，待實機確認）
- [ ] 頭像增加移除功能（回饋修正：相機徽章改**點按**→ bottom sheet「變更頭像（相簿）／拍照／移除頭像」，移除僅有頭像時出現；「移除沒有即時更新」根因＝SDK `getUserProfile` 快取最長 1 天（client.dart L1152）→ 變更／移除後立即以官方 `CachedProfileInformation.fromProfile(outdated: true)`＋`storeUserProfile` 標記過期，待實機確認）（移除頭像應同步更新）（另一根因＝`_loadProfile` 在 avatar url==null 時直接 return，舊頭像停在畫面；已改為清空＋session 旗標 `_ownAvatarRemoved` 壓住 server profile 快取回的舊值直至下次成功更換，待實機確認）（仍失敗，如果清掉 cache 重新抓取？）（批次八實測回饋「頭像需要將軟體重開才會消失」；人類確認頭像**只出現在設定頁**。第九次修正＝旗標改**唯一權威**：①`_loadProfile` 不再「server 回 null 就自動清旗標」（Synapse cache 可能先回 null 後又回舊 url，自動清旗標＝鬼影復活破口），只在**成功設定新頭像**時解除；②kv 寫入由 `unawaited(catchError 空吞)` 改 **await＋失敗如實提示**（落盤失敗無從得知＝重開後鬼影的可能成因），待實機確認）（失敗，暫時放棄）
- [x] 增加隱藏 / 刪除對話功能（隱藏＝本機 app_settings.db v2 `hidden_rooms` 表＋列表底部收合區可取消；刪除＝確認後官方 `Room.leave()`＋`Room.forget()`，待實機確認）
- [x] 投票功能自己也要能按（參考 Element X 設計）（移除 `!isOwn` 條件——官方 msc3381 建立者投票無限制，「結束投票」按鈕保留，待實機確認）
- [x] 私人聊天室無法顯示使用者名稱（改官方 `Room.getLocalizedDisplayname()`（room.dart L228：name→alias→direct chat 成員名）；'Empty chat' 時退回 id，待實機確認）（回饋：聯絡人清單同步套用同一官方 API——contacts_screen 舊邏輯仍是 name→id；配上對方成員 state 即顯示好友名稱）（2026-11-05 回饋「room 內的好友名稱沒有修改到」：訊息列渲染仍是 @ID → chat_screen 新增 `_senderName` 走官方 `Room.getState(RoomMember)`→`User.asUser(room).calcDisplayname()`（SDK user.dart L97：displayname→localpart）＋原 ID 回退；訊號名／頭像 label／回覆預覽三處套用，待實機確認）
- [x] 軟體重新開啟時要求重新登入（但前一次已經登入），需要再重開（根因＝冷啟動 `init` 8 秒逾時被當成「無 session」；改逾時重試一次（12s→30s）且僅 `isLogged()==false` 才走登入，待實機確認）
- [x] 未讀訊息不應出現「顯示為未讀」（回饋修正：長按選單已讀／未讀改**互斥**——未讀只顯示「標記為已讀」、已讀只顯示「標記為未讀」（SDK 官方 `isUnread` 判斷），待實機確認）
- [x] 投票結束變成 ```Unknown message format of type "org.matrix.msc3381.poll.end"``` 沒有在原本訊息顯示票數和結果，且 Element X 沒有顯示結束（根因＝end 事件被 editable 納入→自成一行露 SDK body；且 isPoll 含 `!endedPollIds.contains` → 已結束投票退化成純文字「[投票]」。改：end 事件**不進列**（Element X 同樣隱藏 end），start 事件**恆**用 _ChatPollTile 渲染（tile 內官方 `pollEndedCompat` 顯示「已結束」＋票數），待實機確認）（回饋 2026-11-05「票數要放在最右邊」：_ChatPollTile 選項列改 Spacer 布局——選項文字靠左、票數固定行最右，待實機確認）（票數應顯示在最右邊，不是加個 tab 鍵）（批次八已實作：每列包 `SizedBox(width: double.infinity)`——Spacer 在 shrink-to-child 的 Column 收斂成 0 才會像 tab；吃滿氣泡寬後票數貼右緣，APK 2008 起，待實機確認）（恢復原先設計位置，但改成「：(num) 票」）（批次十完成：撤回批次八滿寬列（SizedBox＋Spacer），恢復緊湊排版——票數跟在選項文字後，改顯示「：N 票」（labelSmall），待實機確認）
- [x] 對話內容全部消失（人類回報 2026-11-05：一對一、加密、全部消失、重開不恢復，Element X 上仍在）。第九次根因＝`_load()` 補抓條件多一個 `messages.isNotEmpty` → **0 筆房間永不觸發補抓**；而 `prev_batch==null` 時 SDK `getTimeline()` 不打 server 直接回 0 筆（不打 server），捲動觸發的補抓又因空列表無捲動高度永不觸發 → 空房間卡死。修正（純 timeline 顯示層，不碰解密）：補抓條件改 `messages.length < 20`（0 筆也觸發）→ `_requestHistory` 內既有官方 /context 重建退路由 `room.lastEvent` bootstrap；`messages.first` 空列表取值改防護，待實機確認）
- [x] 部份訊息抓取失敗，導致對方已經傳送（Element X 已經顯示，但顯示 not verified by its owner，且已經上傳裝置金鑰），但目標沒有收到
- [x] 應在登入成功後即詢問 recovery key 以解密，如果成功即立即解密且不須重開，失敗則顯示錯誤（批次八已實作：登入後官方 `getCryptoIdentityState()`＝initialized 且未 connected → 對話框問 recovery key／密語 → 官方 `restoreCryptoIdentity()`，成功即解密不須重開、失敗顯示錯誤可重試／略過；APK 2008 起，待實機確認）（待測試）
- [x] room 上方名稱仍為 ID，應改為使用者名稱（第九次分析：chat_screen L1402-1404 AppBar 用 `room.name.isNotEmpty ? room.name : room.id`——DM 的 `Room.name` 原始值常為空→退回 ID；修「名稱」應走批次已有官方 `Room.getLocalizedDisplayname()`（room.dart L228：name→alias→direct chat 成員名），待批准後動工）（批次十完成：AppBar 改官方 `getLocalizedDisplayname()`，'Empty chat'／異常回退 room.id 保底，待實機確認）

Suggestions:

- [x] 第一次登入時自動上傳裝置金鑰（**人類批准 2026-11-05，範圍＝「只更動進行順序與自動化」**；零自製加密邏輯：auth.dart 新增 `ensureFirstLoginCryptoIdentity()`——官方 `getCryptoIdentityState()` 判態 → 未初始化且無既有 cross-signing／金鑰備份 account 資料 → 官方 `initCryptoIdentity()`（SDK crypto_setup_extension.dart 官方入口，自動生成 SSSS／cross-signing＋自簽；olm 裝置金鑰 SDK 內建自動上傳 olm_manager.dart L57-73）；已初始化／部份建立 → 不動避免 wipe；失敗回 null 不阻擋登入。新帳號生成的 recovery key 登入後**立即畫面顯示一次**（SelectableText＋複製鈕，human 決定），待實機確認）
- [x] 驗證裝置、診斷功能放在進階設定選項（設定頁新增「進階」分區：裝置驗證移入＋唯讀「診斷資訊」（帳號／homeserver／裝置 ID／登入狀態，SDK client 官方欄位；不含任何金鑰資料），待實機確認）
- [x] RING 註冊完成應自動跳回登入頁，並在開始前提醒使用者需要保管好帳號密碼與 recovery key（前往網頁註冊前彈提醒「保管帳密＋recovery key」確認後才開啟瀏覽器；從瀏覽器返回 App（官方 WidgetsBindingObserver resumed）自動顯示「註冊完成後請在此頁登入」並聚焦輸入欄，待實機確認；測試契約已同步：3 個註冊測試先確認 dialog）
- [x] 主題色應要能即時改變（同既有 ringTextScale 官方 ValueNotifier 模式：main.dart 新增 ringSeedColor notifier，外觀頁選色即時套用，移除「重啟 App 後生效」，待實機確認）
- [ ] 通知功能支援（可走 FCM，沒有則 fallback，如 FCM 需要額外依賴則用軟體直接通知）（**待人類決定依賴**：建議先 flutter_local_notifications 本地通知；FCM 需 google services 設定＝新依賴＋平台設定）（走 local）（批次八已實作 local v0 零依賴：MethodChannel→原生 NotificationManager，App 非前景才通知、去重、Android 13+ 未授權即停；**限制：無 FCM → 進程被殺無推播**；APK 2008 起，待實機確認）（待測試）
- [ ] 支援通話放音裝置調整（參考 Discord）（通話控制列新增揚聲器／送話器切換鈕，走 flutter_webrtc 官方 `Helper.setSpeakerphoneOn`（media_stream_track_impl.dart L83 官方取代已棄用 enableSpeakerphone）；接聽後自動套用偏好，待實機確認）（參考 /LINE_ref/dc/1793614407662.jpg）（沒有專門控制的按鈕）（批次十根因＝按鈕早已在 **1:1 通話**控制列（call_screen L544-548），但**群組通話**（group_call_screen）控制列漏掉——你實測的是群組通話。補上同款按鈕：`_speakerOn` 狀態＋官方 `Helper.setSpeakerphoneOn`（加入通話後即套用偏好；切換失敗如實提示、回退 UI），位於「切換鏡頭」與「分享螢幕」之間，待實機確認）（**請依照 Discord 設計修改**）![Reference from DC](./LINE_ref/dc/1793614407662.jpg)（批次十一次完成：1:1 與群組通話的按鈕都改開 **Discord 式輸出選單**——底部 sheet「選擇音訊輸出」＋分組「這個電話」＝電話（聽筒）／喇叭兩項、radio 顯示當前選擇（骨架樣式：主題色；文案照 DC 範本格式待人類定稿）；點選後走同一官方 `Helper.setSpeakerphoneOn`，失敗提示＋UI 回退。披露：DC 分組內另有藍牙／耳機項目——官方 Helper 無裝置清單來源，現階段僅兩項，待實機確認）（待處理外部裝置）
- [x] 訊息支援草稿功能（app_settings.db v3 新增 `drafts` 表（per-room 本機持久化）：進入聊天室還原草稿、離開自動保存、送出成功即清除，待實機確認）
- [x] 通話紀錄應同時顯示在聊天室中（timeline 過濾加入官方 `EventTypes.CallInvite`（event_types.dart L28），以 content 的官方 `video` 欄位顯示「語音／視訊通話」行；hangup/reject 不另列避免洗版；本機 call_log 另存完整紀錄，待實機確認）
- [ ] 應有顯示已讀功能（**程式碼已有**：chat_screen L1430 `_isReadByOthers`＝官方 receipts、自己的最新訊息顯示「已讀」——請人類實測若看不到，回報場合（1對1／群組）與對方 App（Element X 是否回傳／receipt 訊息），再依 SDK receipts 顯示條件修正）（都沒有看到）（批次八已實作：receipt 走 sync ephemeral 不改 lastEvent → 原只在 lastEvent 變更才 reload＝已讀永不重畫；現 `_syncSub` 比對官方 `Room.receiptState` 摘要，有變即重畫；APK 2008 起，待實機確認）（沒有看到，暫時放棄）
- [ ] 多語言支援（**待人類決定範圍**：支援哪些語言、是否只做 UI 字串還是涵蓋 i18n 框架）（i18n，參考 LINE 提供語言截圖（待提供））
- [x] 修改軟體 icon（/design/drawing_icon.svg or drawing_icon_update.png）（以人類提供 design/drawing_icon.svg 經本機 inkscape 生成 5 密度啟動圖示 mipmap-{m,h,xh,xxh,xxxh}dpi/ic_launcher.png（48/72/96/144/192px），manifest 既指 @mipmap/ic_launcher 無需改；零新依賴，待實機確認）（改成滿版 icon）（批次九修正：批次八用 `--export-area-drawing` 裁到「繪圖邊界」把**頁面下方被切掉的半圓**也裁進圖＝整顆圓＋下方露白（即「改壞」）；改 `--export-area-page` 以完整 512×512 頁面匯出＝桃底滿版、Ring 弧貼底邊（原設計），5 密度已重生成並目視驗證，待實機確認）（使用者 如果在 Android icon 圖形用方形以外的圖形就會沒辦法滿版）（批次十一次根因＝Android 8+ launcher 會遮罩（圓形／squircle），方形 PNG 永遠露不出滿版。修法＝官方 **Adaptive Icon**（零新依賴）：①新增 `mipmap-anydpi-v26/ic_launcher.xml`（背景＝`drawable/ic_launcher_background.xml` 桃色 #FFBD9F 全滿版——遮罩裁到哪都填滿＝滿版）；②前景＝Ring 圖形**去背縮入官方安全區**（108dp 畫布中央 66dp 圓＝61%），生成 5 密度 ic_launcher_foreground.png（108/162/216/324/432px，四角透明已驗證）；③舊方形 PNG 保留作 API 25- fallback，manifest 免改。**注意：Ring 在圓形遮罩下會被裁——前景擺位已縮進安全區，實機看遮罩後由你調整**，待實機確認）
- [x] 新增草稿功能（未發訊息）（與「訊息支援草稿功能」同一功能：app_settings.db v3 `drafts` 表 per-room，待實機確認）
- [ ] CLI 模式（**待人類定義範圍**：CLI 要做什麼——傳訊？管理？跑在桌面終端機？）（For 電腦版終端機，後續再執行）
- [x] 訊息偵測是否有 URL 並可點選（批次十完成：純文字訊息 body 以 `_linkifiedBody` 偵測 http/https（RegExp、零新依賴）→ URL 段以可點樣式（主題色＋底線）呈現，點按走既有依賴 url_launcher `launchUrl(externalApplication)` 開外部瀏覽器；行尾標點自動剝離；解析／開啟失敗靜默；待實機確認）
