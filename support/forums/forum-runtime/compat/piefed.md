# 投票互通修補

此修補供上游評估，並未部署到公開站。使用可信任的原始碼，在對應儲存庫根目錄套用 patch -p1。先執行 git apply --check 可確認目前版本適用。重播使用 piefed-votes.json 的公開活動欄位，並以模擬儲存、權限及鎖執行上游函式。重播不會向公開站發送請求。

- [NodeBB](https://github.com/NodeBB/NodeBB/blob/master/src/activitypub/inbox.js) 使用 nodebb-undo.patch。執行 node check-nodebb.cjs /path/to/NodeBB/src/activitypub/inbox.js 。遠端文章使用資料庫已存在的 ActivityPub URL，繼續檢查投票權限。此修補只處理 Undo，不處理公開站拒絕新帳號活動的 HTTP 400。
