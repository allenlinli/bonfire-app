# 投票互通修補

此修補供上游評估，並未部署到公開站。使用可信任的原始碼，在對應儲存庫根目錄套用 patch -p1。先執行 git apply --check 可確認目前版本適用。重播使用 nodebb-votes.json 的公開活動欄位，並以模擬儲存、權限及鎖執行上游函式。重播不會向公開站發送請求。

- [PieFed](https://codeberg.org/rimu/pyfedi/commit/dc60b87ea90aa3b32a6740d3e30de414a177dabf) 使用 piefed-like.patch。執行 python3 check-piefed.py /path/to/pyfedi 。同一正票重複送達時保留目前票數，站內操作與明確 Undo 仍可撤票。測試文章、回覆、預設作者票、第二讀者、連續兩次 Like 和兩次 Undo。
