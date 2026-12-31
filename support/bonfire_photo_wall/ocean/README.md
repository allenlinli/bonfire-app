## Ocean 1.1.2 Community 容器

在工作區的 bonfire-app/data/ocean 使用 compose.override.yaml（範本在本套件 ocean/ 內），以唯讀方式掛載 bonfire_photo_wall。Compose 預設會讀取這份覆寫檔。若明確傳入 -f，必須同時列出兩份設定。首次換用掛載前須先備份容器中 /opt/app/data/uploads 並放進主機的 ./uploads。此步驟只在原本沒有掛載時需要。請保留資料庫 volume。

Web 啟動時先沿用 Ocean 的 launch.sh。登入頁開始回應後，start.sh 呼叫 Bonfire release 的 rpc 載入套件。load.exs 對預編譯版的路由在記憶體加入 GET /photos，沿用 dashboard 的 browser 與 user_required 驗證。若原本已經有照片牆路由，會檢查其設定。原始碼安裝不需要此適配程式。這個方法依賴該版 Phoenix 路由結構與 BEAM 除錯資料，升級映像時需重新驗證。

在 data/ocean 目錄用以下指令檢查。正常啟動會記錄 [photo-wall] ready /photos，未登入存取應轉址到 /login。健康檢查會同時檢查啟動標記與 HTTP 狀態。重新載入新的套件程式只需重啟 web。

```sh
docker compose restart web
docker compose ps web
docker compose logs --tail 200 web | grep -F '[photo-wall]'
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' http://localhost:4088/photos
```
