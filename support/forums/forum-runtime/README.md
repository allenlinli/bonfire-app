Run from support/forums after installing the vote policy PR for this legacy release. Supply private db.env, peerdb.env, web.env and peer.env files before starting. Use dedicated local databases only. The historical IDs in verify.sh refer to the original local trial.

# 本機 Bonfire 論壇

在此工作區執行 `./forum-runtime/start.sh`，完成後開啟 http://localhost:4092/forums 。資料庫保存在 bonfire-forums 專用的 Docker volume，僅綁定本機介面。停止使用 `docker compose -f forum-runtime/compose.yaml stop`。本機的 db.env、web.env 是私人設定，請勿提交。

這是完整的 Bonfire Community release。因為容器已預先編譯，啟動腳本會在這個獨立實例內載入擴充套件，透過原有的路由巨集重新編譯 Router，並額外加入三條論壇路由。直接重啟容器後要再執行啟動腳本。正式建置請使用 bonfire_forums/README.md 的 Mix 安裝方式。

這個實例允許訪客讀取公開論壇。首次匯入使用本機帳號 forumreader 和 Bonfire ActivityPub 轉接器解析 https://programming.dev/c/linux，再從群組的公開 outbox 取得 Announce，交由 Bonfire 處理。沒有建立自動訂閱。若要手動更新這個已存在的群組，在本目錄執行以下命令。

```sh
docker compose exec -T web ./bin/bonfire rpc 'Code.eval_file("/scripts/sync.exs")'
```

本機 URL 無法接收公開網路的跨站回呼。瀏覽用的實例沒有部署至外網。

## 雙站聯邦測試

此工作區另有一個完整 Bonfire 實例，兩站各自使用 PostgreSQL volume。Docker 共用網路命名空間，兩站僅允許對方的 localhost 連接埠作為本機聯邦目的地。四份 env 檔都留在本機。

- [第一站的測試論壇](http://localhost:4092/forums/01MB2DF1WCXSFWYF9KPPY45NJ4) 由 forumtester 訂閱。
- [第二站的原始討論](http://localhost:4096/discussion/01MB2DFKA5YBA6PTE0E5EFNX0F) 由 labhost 發表。
- 站台間透過 ActivityPub Follow、Join 和 Accept 建立訂閱。未對外部 Linux 社群送出票、回覆或訂閱。兩個測試容器需同時運行。
- 在第一站按讚、撤回、再按讚，第二站 Bonfire.Social.Likes.liked? 依序回傳 true、false、true。兩邊都有 Undo Like，沒有 Dislike。
- 第一站的回覆在第二站寫入原文討論串。第二站分批發出三篇測試貼文，包含重啟第二站後的第三篇，均經由原訂閱自動投遞。沒有使用 sync.exs 搬運測試資料。
- 可在此目錄執行 `./verify.sh` 查看兩站收件記錄。這是本機測試用的固定資料集，後續自行取消讚或刪文會改變結果。

## 0.2.0 驗收與上游追蹤

- [群組內搜尋 #2416](https://github.com/bonfire-networks/bonfire-app/issues/2416)、[跨群組追蹤 #2422](https://github.com/bonfire-networks/bonfire-app/issues/2422)、[新活動 #2421](https://github.com/bonfire-networks/bonfire-app/issues/2421) 使用原生 FeedLoader 與 Seen。未讀依帳號已讀狀態計算，與每次造訪時間不同。
- [論壇 #452](https://github.com/bonfire-networks/bonfire-app/issues/452) 與 [互通 #673](https://github.com/bonfire-networks/bonfire-app/issues/673) 已關閉，沿用 Community。保留 [#1744](https://github.com/bonfire-networks/bonfire-app/issues/1744) 提到的 Undo Like，不提供 Dislike。[#2503](https://github.com/bonfire-networks/bonfire-app/issues/2503) 是 Lemmy 來源文章的按讚，和這次 Bonfire 作者自投方向不同。
- 啟動本機預覽後每 15 分鐘讀取三個公開測試區 outbox 的最新頁，每站最多查三筆符合條件的來源站公開貼文。以群組與物件網址辨識已處理的 Announce。此補抓不涵蓋所有轉站文章、票數、編輯、刪除和回覆，無法取代 HTTPS inbox。停止預覽會停止補抓。若要單獨停止，可在 web 的 Bonfire RPC 執行 GenServer.stop(ForumCatchUp)。讀取狀態用 :sys.get_state(ForumCatchUp)。
- 在本目錄執行下列命令可檢查本機群組隔離、已讀、私人群組、跨站投票與公開測試證據。兩項資料庫寫入測試都會回滾。public/scripts/trial.exs 會對外發布，請勿重跑。

```sh
docker compose exec -T web ./bin/bonfire rpc 'Code.eval_file("/scripts/verify_reading.exs"); Code.eval_file("/scripts/private_check.exs")'
./verify.sh
python3 -B public/audit.py
python3 public/verify.py
```

[NodeBB inbox](https://github.com/NodeBB/NodeBB/blob/master/src/activitypub/inbox.js) 的 Like 能用遠端網址找文章，Undo Like 僅接受本地 post。compat/nodebb-undo.patch 是給 NodeBB 維護者評估的本機修補，未送出 PR。以可信任的 NodeBB 原始碼套用修補後，執行 node compat/check-nodebb.cjs /path/to/patched/inbox.js 可測試本地與遠端 ID、不存在的文章和權限拒絕。測試使用模擬儲存及權限，仍需 NodeBB 實機驗收。

## 0.3.0 真實資料展示

本機預覽增加 programming.dev 的 Linux 和 piefed.social 的 Fediverse 兩個公開社群。每 15 分鐘每站檢查最多 5 筆同站公開活動，前兩篇各檢查最多 2 筆同站第一層公開回覆。另保留原有三個公開測試區的基本補抓。名單固定，不依個人收藏或追蹤決定外站請求。預覽的範圍有限，正式部署需要可連入的 HTTPS ActivityPub 服務及群組訂閱。

可在這個目錄內執行以下驗證。使用本機兩個測試帳號的 LiveView 掛載及事件處理函式，寫入交易最後回滾。需要保留既有測試資料集。

```sh
docker compose exec -T web ./bin/bonfire rpc 'Code.eval_file("/scripts/verify_library.exs")'
```

library-report.html 是驗證期間選取的公開測試資料快照，僅供閱讀，不提供帳號存取。library-sample.json 是當次結果，使用 python3 library_report.py 可重新產生報告。
