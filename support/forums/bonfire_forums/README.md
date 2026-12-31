# Bonfire Forums

預設供已登入使用者瀏覽聯邦論壇的 Bonfire 擴充套件。使用原有的 Group Actor、群組和貼文資料，沒有額外的資料表、投票紀錄或 ActivityPub 收件匣。

## 安裝

這個版本對應工作區的 Bonfire，包含 bonfire_classify 42443143、bonfire_ui_groups eec9f807，以及支援 known_groups 與 runtime_filters 的 Social 和 UI Social。保留此分支的 support/forums/bonfire_forums 目錄，在主程式 config/deps.path 加入以下一行，保留原有設定。

```toml
bonfire_forums = "support/forums/bonfire_forums"
```

在已設定好 flavour 與資料庫的 Bonfire 開發環境，於 bonfire-app 執行以下指令，然後重啟服務。

```sh
mix deps.get
mix ecto.migrate
mix phx.routes | grep forums
```

確認已啟用 Groups、Classify、UI Social 與 ActivityPub，且主程式有載入 config/bonfire_classify.exs 的 in_groups 欄位。若自行維護 ActivityPub 設定，請在原有的 skip_activity_types 保留 "Dislike" 並重新編譯。工作區的 config/bonfire_federate_activitypub.exs 已包含這一項。擴充套件沒有變更全站設定。

## 使用

- /forums 顯示已知群組的討論。Hot 採最近七天的 Bonfire 人氣分數，權重由主站設定，包含讚、轉發與回覆。Active 依最近活動排列並合併同一討論串。New 依主題建立時間排序。
- /forums/explore 先搜尋這個站台已知的群組名稱和帳號。按 Search Catodon 才會向 https://catalog.catodon.rocks/api/v1/forums 送出目前已提交的關鍵字，空白時按活躍度列出。每次最多 20 筆，使用目錄的游標繼續翻頁，排除標示為 NSFW 的項目。搜尋結果來自第三方，可能包含本站尚未審核或無法連線的社群。可用下列設定停用外部目錄。
- Open in Bonfire 會透過 Bonfire 的聯邦轉接器解析所選網址，僅接受 Group，並依目前使用者的權限開啟。僅可預覽的群組會導向原生加入申請頁。查詢目錄不會自動追蹤論壇。
- /forums/群組ID 顯示該群組與可讀子主題的討論。按 Join or post 進入群組加入或發文。版主可進入待審投稿、成員和管理設定。實際操作由原生 Groups 檢查權限。
- 使用內建 Like 作為正票，再按一次可撤銷。沒有反對票或正負票相減。跨站互動取決於對方支援的 ActivityPub 行為、本站聯邦政策和已同步內容。目錄列有某個平台並不代表該站能完整互通。

```elixir
config :bonfire_forums, :catalog, false
```

## 驗收

在 Bonfire 測試環境執行 `mix test support/forums/bonfire_forums/test/forums_test.exs`。上線前以兩個不同權限的帳號確認私有群組的預覽和版主管理。分別以 Lemmy、PieFed、NodeBB 測試站驗證加入、收發主題與回覆、Like 和 Undo Like，並檢查收到 Dislike 後讚數不變。原生群組和聯邦操作需要完整主程式、資料庫與背景工作程序。


若要開放訪客讀取公開討論，請在主程式編譯前設定 `config :bonfire_forums, :public_read, true`。訪客仍受 Bonfire 閱讀權限限制，只能從目錄前往來源網站，不能觸發遠端群組匯入。Lemmy 的群組轉送使用 Announce，因此三種排序都保留群組轉送活動。遠端轉送的排序時間和互動數以本站收到的活動為準。

## 0.2.0 閱讀與搜尋

- 在 /forums 或單一群組輸入關鍵字，查詢本站已收到且有權閱讀的標題、摘要及內文。百分號和底線視為一般文字。結果依活動 ID 由新到舊排列，每頁 20 筆，含回覆。搜尋不會送到 Catodon。
- 登入後使用 /forums?joined=1&unread=1 追蹤已加入群組。Unread 可單獨切換，第一頁每 45 秒重新讀取本站。標為已讀只使用伺服器當頁的活動，沿用 Bonfire 帳號層級 Seen 記錄。搜尋與未讀模式採精簡清單，點開討論後使用原生回覆與正票。
- 跨站計票由來源站決定。作者自投可能遇到預設票或切換行為，本站不偽造遠端票數，也不以 Dislike 補償撤票。

## 0.3.0 收藏與追蹤

登入後 /forums 預設顯示最新討論，每頁 20 筆。Hot、Active、New 保留在「熱門與活躍動態」。訪客可使用 /forums?view=list 瀏覽已公開討論。

- 「收藏」儲存個別文章或回覆，使用 Bonfire 原生 Bookmarks。/forums?view=saved 只列出自己有權閱讀的論壇收藏。
- 「追蹤討論串」開啟首篇的 Bonfire Notify Bell。從回覆也可追蹤整串，或點「追蹤中」取消。/forums?view=following 依本站活動顯示追蹤的首篇和可讀回覆，可加上 unread=1。前往個別群組會縮小範圍。取消收藏不會取消追蹤。
- 上述操作只變更本站狀態。追蹤沿用原生通知偏好與權限，能收到的回覆取決於本站實際接收和匯入的活動。沒有向 Lemmy 或 PieFed 代送私人追蹤名單。追蹤清單首頁每 45 秒重新查詢本站。
- 搜尋含 Bonfire 存為 Media 的外站文章。非群組直接轉送的可讀公開回覆也能列出，限可讀首篇屬於目前群組範圍者。此版需要 bonfire_notify、bonfire_files、bonfire_social 及支援原生 Bells 的 Community 版本。
