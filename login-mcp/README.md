# Bonfire 本機 1Password Login MCP

這個 macOS stdio 服務讓 Codex 或 Pi 在獨立、無頭的 Chrome 裡登入並操作本機網站。每條 MCP 連線有自己的授權。預設 15 分鐘，最短 1 分鐘、最長 60 分鐘，過期或斷線就關閉該瀏覽器。它不會登入你平常使用的 Chrome。

## Service Account 設定（0.3.0）

執行 `npm --prefix login-mcp run vault:provision` 可建立 **Bonfire Agent** 專用保管庫與同名的 30 天 Service Account。建立時只授予該庫 **read_items**，不含寫入、分享或建立保管庫。登入和診斷不使用你的個人 CLI 授權。Token 交由 macOS 鑰匙圈管理，請勿貼在聊天或寫入專案、Shell 設定或 MCP 設定。

1. 在 **Bonfire Agent** 內新增一筆下表所列的 **Login**。使用測試帳號，填入標準 Username、Password 和完整 Website。標題須唯一。只需新增你要測試的站點。庫內每個項目對此 Service Account 都可讀取。
2. 可鎖定 1Password 撤銷先前的個人 CLI 授權。若不再需要個人 CLI，可在 Settings → Developer 關閉 Integrate with 1Password CLI。這不會影響使用 token 的登入流程。若個人 CLI 整合仍啟用，這個 MCP 的限制無法約束其他程式自行要求個人 CLI 授權。
3. 從 專案根目錄重開 Codex 工作階段。Pi 使用 /reload。首次連線時核對 bonfire_login 的啟動命令，確認為本專案設定。舊版 MCP 行程需重新啟動才能使用新流程。
4. 每次登入前請確認信任當前 localhost 的網站，核對系統提示中的項目、地址及時限，再使用 Touch ID 或系統驗證批准。登入失敗時不會切換至個人帳戶。
5. 在專案根目錄執行 `npm --prefix login-mcp run doctor`，可查驗本機鑰匙圈是否已有項目和兩個公開表單。若要核對身分及保管庫範圍，執行 `npm --prefix login-mcp run vault:verify` 並核准系統提示。兩者都不讀取網站 Login。

| MCP site | 1Password 項目標題 | Website | login_visit 快捷頁面 |
|---|---|---|---|
| bonfire | Bonfire Local 4088 | http://localhost:4088/login | feed、notifications、settings、profiles |
| forums | Bonfire Local 4092 | http://localhost:4092/login | 上述頁面及 forums |

建議選只有一個身分的測試帳號。若同一帳號有多個身分，可在 1Password 項目使用該站支援的 @username。服務不會替你選擇身分。

## 可以直接交給 agent 的指令

> 用 bonfire_login 的 login_open 登入 bonfire，授權 15 分鐘。用 browser_navigate 前往 /feed/local，等 browser_wait 的 liveView 為 true，再用 browser_snapshot 找到通知按鈕並點擊。用 browser_screenshot 回傳結果，最後用 login_close 關閉。如果遭到拒絕就停止，不要重試或向我要密碼。

| 工具 | 參數範例 | 結果 |
|---|---|---|
| login_open | `{"site":"bonfire","minutes":15}` | 先查公開表單，再提示本人驗證。確認受保護頁後回報 active 和 expiresAt |
| login_status | `{}` | 授權狀態 closed、pending 或 active，不刷新期限，也不代表網站仍接受此登入 |
| login_visit | `{"screen":"notifications"}` | 重新檢查受保護頁，回報主內容與導覽是否存在、表單、文章和按鈕數量 |
| login_close | `{}` | 取消待核准要求或立即關閉這條連線的瀏覽器 |
| browser_navigate | `{"path":"/feed/local"}` | 前往核准站點的任意站內路徑，可含查詢參數 |
| browser_snapshot | `{}` | 畫面文字、可見控制項的位置與 CSS 選擇器、LiveView 連線狀態 |
| browser_click | `{"text":"Notifications"}` | 可改用 selector，或同時提供 x、y 座標 |
| browser_fill | `{"selector":"input[type=search]","value":"Bonfire"}` | 輸入一般測試文字，不可提供帳密 |
| browser_press | `{"key":"Enter"}` | 按鍵，可指定目標 |
| browser_wait | `{"liveView":true}` | 等待 LiveView 連線。也可以等 selector 或 text 出現，指定 hidden 為 true 可等到消失 |
| browser_view | `{"action":"resize","width":390,"height":844}` | 也支援 scroll、hover、select、back、forward、reload |
| browser_screenshot | `{}` | 以 MCP 圖片回傳目前視窗的 JPEG |

同一條連線的工具會操作同一個分頁。目標有多個相符項目時可指定從 0 開始的 index。建議先等 LiveView 連線，再操作控制項，最後等待特定結果文字，避免只檢查網頁載入就誤判成功。靜態頁沒有 LiveView，請直接等待畫面元素。

## 登入和操作是兩個階段

1. 登入頁面停用腳本及外部資源。帳密只填入獨立的暫時表單。MCP 的操作、截圖與快照工具在核准與登入中都不可用。
2. 確認受保護頁面後，關閉表單所在的整個瀏覽器環境，再建立正常執行 JavaScript 與 WebSocket 的新分頁，從 /switch-user 開始。歷史記錄中沒有登入表單。MCP 不提供讀取密碼、Cookie、原始網路請求、任意 JavaScript 或連接 DevTools 的工具。
3. **登入後看到的資料與能做的操作取決於該帳號。** 畫面與截圖可能包含帳號名稱、email、私訊等內容，也可能保存在對話中。點擊可造成發文或修改資料。只在授權範圍內測試。請勿將任何帳密傳入 browser_fill 或對話。
4. 直接導覽限於原站，會封鎖外站請求與彈出視窗，外部圖片等可能無法顯示。此限制並非作業系統網路隔離。回到登入頁、出現密碼欄或失去分頁時，工具會阻止讀取或關閉授權。SSO、TOTP 和 passkey 登入未支援。

## 授權邊界

- 這是自建的 CLI 整合。服務以 1Password CLI 讀取一筆指定項目，核對 Login 類型、標題和網站，使用標準帳密欄位。明文會經過 op、MCP 服務、Chrome 暫存表單和目的站。服務不把這些值寫入診斷、工具回應或設定檔。沒有 1Password 官方 Agentic Autofill 的隔離保證。
- 伺服器透過 Playwright 的私有瀏覽器環境取得表單，停用網頁腳本和額外請求，在 Chrome 填入欄位，由另一個獨立瀏覽器環境的請求用戶端向固定位置提交帳密和 CSRF 欄位。登入時拒絕自動追蹤重新導向。Bonfire 需要登入 POST 回傳同源 302 或 303，接著 /switch-user 必須回傳 main#switch-user。驗證失敗即關閉，不重試。
- 從 macOS 核准時開始計時，包含後續服務帳戶驗證及讀取時間。檢查頁面不會延長授權。到期、關閉或中斷會丟棄該瀏覽器的登入狀態，未撤銷網站端的 session、其他裝置或 Service Account token。關閉其他 agent 的會話需要分別到各自的連線執行 login_close。
- **只適合可信任的開發環境和專用測試帳號。** localhost 連接埠只限定目的地，無法證明監聽程式的身分。能修改本站原始碼、服務、相依套件，或有相同 macOS 使用者完整 shell 權限的 agent 仍可能接觸敏感資料。不要在這種模式下使用正式帳密或重複使用的密碼。若要防範惡意 agent，需要把服務和登入目的站都放到 agent 無法修改或讀取的隔離環境，並限制其其他工具。

## 30 天到期、更新與撤銷

- 服務帳戶的有效期與 MCP 單次瀏覽器授權是兩個時限。停用服務帳戶不會立即關閉現有分頁，請另用 login_close。設定時伺服器端授予的權限為 read_items，執行時另外核對 service account 類型、唯一可見的庫名、儲存的庫 ID 和每個登入項目的庫 ID。這些檢查不會對保管庫試寫。
- Token 存放於 Mac 鑰匙圈的「Bonfire Login MCP — Bonfire Agent」。請保護 Mac 登入帳號。原生程式只在呼叫 op 的子程序中設定 OP_SERVICE_ACCOUNT_TOKEN，未將 token 交給 Node、Chrome 或 agent。使用者有權執行的其他程式仍須信任。更新或重新編譯原生程式後，系統可能再次要求鑰匙圈權限。
- 更新時請在 [1Password Service Accounts](https://www.1password.dev/service-accounts/get-started) 為原保管庫建立新的限時唯讀服務帳戶，或依 1Password 管理介面輪替。只選該庫與讀取項目，保持其他權限關閉。手動安裝前須自行核對唯讀權限。於自己的 Terminal 執行 `npm --prefix login-mcp run vault:setup`，在隱藏輸入提示貼入新 token，驗證完成後執行 vault:verify 並撤銷舊服務帳戶。別把 token 放在授權給 agent 的保管庫裡。
- 緊急撤銷請在 1Password 管理介面撤銷該 Service Account，並關閉各 MCP 連線。如不再使用，可到鑰匙圈存取刪除上面所列的本機項目。
- `vault:provision` 是獨立於 MCP 工具的首次建置指令，會要求 macOS 核准與個人 1Password CLI 授權。它只在單一帳戶、沒有同名保管庫且沒有本機項目時建立新庫和服務帳戶。已設定的機器不必重跑。

## 其他本機表單

在信任的 `policy.mjs` 的 sites 內新增設定後重新啟動 MCP。僅支援 http://localhost 的固定埠、傳統 POST、隱藏 CSRF 欄位、成功後同源 302 或 303，以及可直接 GET 驗證的受保護 HTML 頁面。請只為開發用帳號新增設定。例如以下是另一個本機應用的格式，預設沒有啟用。

```js
demo: localSite({
  port: 3000, item: 'Demo Local 3000', loginPath: '/sign-in',
  form: '#sign-in', username: 'email', password: 'password', csrf: '_csrf',
  protectedPath: '/dashboard', marker: 'main#dashboard',
  pages: { dashboard: '/dashboard' }
}),
```

## 維護

需要 Node 22 以上、Swift 編譯器、1Password CLI 和 Google Chrome，首次自動建立服務帳戶另需桌面版整合。移到另一台 Mac 時，先檢查 vault.swift、policy.mjs、register.mjs 的執行檔路徑。在 login-mcp 下執行以下指令。

```sh
npm ci --ignore-scripts
npm run build
npm test
npm run register
npm run doctor
```

測試使用假的本機網站和虛構資料，不會觸發系統核准或讀取真實 Login。register 只新增不存在的專案檔，遇到不同內容會停止。已存在的設定需自行合併 bonfire_login 項目。移除時只刪除該項目，保留其他 MCP 設定。相關檔案為專案根目錄下的 .codex/config.toml、.pi/mcp.json 和 .pi/mcp-adapter.json。

若收到 service_account_not_configured 請檢查鑰匙圈。service_account_auth_failed 或 service_account_vault_mismatch 表示服務驗證或保管庫範圍檢查未通過，可用 vault:verify 確認。login_item_unavailable 時請檢查專用庫內的標題、Login 類型、網址和帳密欄位。若收到 unexpected_login_page，檢查開發站、表單結構與連接埠。若出現 sign_in_not_verified 或 page_unavailable_or_expired，先檢查開發站是否需要額外驗證、選擇身分或是否有重導，不要反覆送出登入資料。

若有 Elixir，可另執行 `npm run test:liveview`。測試透過本機 Phoenix 站、模擬核准與虛構帳密，驗證 LiveView 連線、按鈕事件、表單送出、伺服器更新、手機截圖與撤銷。缺少 Phoenix 套件時會以 Mix.install 安裝測試相依套件。
