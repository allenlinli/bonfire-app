# Bonfire WhatsApp 登入

此部分提供驗證與帳號綁定。HTTP 路由、表單與安裝指引由後續介面整合提供。

## WhatsApp Cloud API

| 環境變數 | 內容 |
| --- | --- |
| WA_BUSINESS_ID | Meta Business Portfolio ID，作為 BSUID 的命名範圍 |
| WA_BUSINESS_NUMBER | WhatsApp 商業號碼，含國碼，只填數字 |
| WA_PHONE_NUMBER_ID | Cloud API 的 Phone Number ID |
| WA_APP_SECRET | 驗證 webhook 簽章的 Meta App Secret |
| WA_VERIFY_TOKEN | 自訂的 webhook 訂閱驗證密鑰 |

設定實際公開 HTTPS 網域、Bonfire 的 public scheme 與 SMTP。將 Meta 的 webhook 指向 `https://你的網域/auth/whatsapp/webhook` 並訂閱 messages。需保留 Bonfire.UI.Common.RawBodyReader，以原始 JSON 位元組驗證 X-Hub-Signature-256。反向代理及應用程式紀錄應排除 webhook 本文、預填訊息和驗信連結的查詢參數。

收到已簽章的預填訊息後，從 messages[].from_user_id 或發送者對應的 contacts[].user_id 取得 BSUID。隱藏號碼時只接受能明確配對的資料。缺少 BSUID 或兩處 ID 不一致時提供 email 登入選項。此流程只接收 WhatsApp 訊息，無需申請 OTP 範本或提供發送權杖。詳見 [AWS WhatsApp BSUID 說明](https://docs.aws.amazon.com/social-messaging/latest/userguide/receive-message-bsuid.html)。

## 狀態與測試

- 預填訊息有效 5 分鐘，伺服器只接受第一次有效回呼。暫存資料與驗信連結限時 15 分鐘，重寄會使舊連結失效。每 5 分鐘清理過期紀錄。
- 只有建立流程的瀏覽器可送出後續表單。預填訊息可以被轉傳，回呼只能確認發送者的 WhatsApp 身分。已綁帳號在新瀏覽器另需驗證原信箱，且無法變更收件地址。驗信後會設定效期 30 天的加密 HttpOnly Cookie，帳號撤銷舊工作階段時一併失效。首次註冊請只傳送自己開啟的預填訊息，避免被誘導將 WhatsApp 綁到他人建立的帳號。
- 每個 Account 最多綁一個 WhatsApp，反向也唯一。綁定表只存 Business Portfolio ID 與 BSUID 組合的雜湊及 Account ID。已存在的 email 須先驗信、登入對應帳號、再確認綁定。
- 在隔離測試資料庫建立首位使用者 localadmin，開放註冊，使用虛構設定及 WA_ACCESS_TOKEN=local_only。可用 `WA_TEST_EXISTING_USER` 指定另一個已存在的 username。在已啟動的測試版 Bonfire 中執行 `Code.eval_file("support/bonfire_whatsapp/test/flow_check.exs")`。檢查程式只供獨立測試節點使用，期間會切換成模擬傳送。
- 本機測試在 Bonfire Community 1.1.2 發行版動態載入 extension 與表單。對外啟用前仍需以目標發行版和 Meta 測試號碼實測預填訊息、回呼與 SMTP 投遞。
