# Bonfire 照片牆

登入後開啟 /photos。探索、追蹤中和文章分別使用 Bonfire 的 explore、my 和 articles 動態。點照片回原討論串，回覆與互動都沿用 Bonfire。網格為 3:4，每列 3 格，內容區達 720px 後為 4 格，980px 後為 5 格。右上可切換單欄。每次讀取最多 24 筆，套用閱讀權限、敏感標記、警告與封鎖關鍵字後，可能少於 24 筆。

## 安裝

將 support/bonfire_photo_wall 複製到 bonfire-app 的同層目錄。在 bonfire-app/config/deps.path 保留已有設定並加入一次以下內容。這是 Git 忽略的本機設定，部署至其他機器時也要配置。

```toml
bonfire_photo_wall = "../bonfire_photo_wall"
```

使用已設定 flavour、資料庫與依賴的 Bonfire 開發環境，在 bonfire-app 執行以下指令。

```sh
mix deps.get
mix phx.routes | grep photos
```

重新建置或啟動服務。此套件沒有新的資料表。請使用包含 Bonfire.UI.Social.ActivityLive.can_read?/2、Bonfire.Boundaries.BlockKeywords 和 Bonfire.Files.RemoteMedia 的工作區相容版本。手機與桌面使用同一個響應式網頁。原生容器須連到已啟用此 extension 的站台。

## 圖片選擇

1. 優先採用貼文附件中指定的封面，再選其他可用的圖片。遵守遠端媒體待快取標記。未解析成附件的外站 HTML 圖片不會直接抽取。
2. 選用 [Pexels 免費 API](https://www.pexels.com/api/)。在伺服器程序環境設定 PEXELS_API_KEY 後重啟。若有 CSP，需允許 img-src https://images.pexels.com。首次連線時伺服器按固定 13 個主題各查一次，成功結果在每個節點記憶體保留一天，全部失敗則等 15 分鐘再試。實際查詢由下一次連線觸發。中文或英文 hashtag 優先，其次比對標題、摘要和本文。主題詞表在 lib/cover.ex。搜尋不傳送貼文、原始標籤或使用者資料。瀏覽器直接向 Pexels CDN 載入配圖，會暴露讀者 IP，已停用 Referer。配圖附攝影師與 Pexels 連結。
3. 沒有金鑰、查無相符主題或 API 失敗會使用本機 SVG 插畫與短摘錄。圖案和配色依主題與貼文產生，不需模型或 API。所有替代封面僅供瀏覽，沒有修改原貼文或同步到聯邦。

## 驗收

正式站請以兩個不同權限的帳號測試受限貼文、敏感標記、隱藏詞、文章封面、多圖、翻頁以及原討論串。若啟用 Pexels，檢查配圖署名與原圖優先順序。移除 deps.path 的對應行並重建即可停用。

## 原生互動與計數

照片下的 Bonfire ActionsLive 提供回覆、轉發、按讚與收藏，會按當前使用者權限調整。單欄額外顯示更多選單。使用 Bonfire 帳號的「Show activity counts」偏好控制計數可見性。原始畫面批次載入 like_count、boost_count 和回覆資料，後續互動由原生元件處理。
