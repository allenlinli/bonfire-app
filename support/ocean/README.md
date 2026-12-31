# Ocean 與台灣繁中

主程式收錄 Ocean 淺色與深色主題、台灣繁中 Gettext 語系檔與測試。此目錄保存跨儲存庫的整合差異。原始 Community 測試環境使用主程式 0a0d88f。合併上游 0f6fe4a 後，已依新版 mix.lock 更新 UI 補丁並檢查套用相容性。Mix 不會自動套用補丁。獨立擴充的完整原始碼、資料庫、憑證與使用者設定不在此目錄。

## 套用方式

請先依主程式文件準備 Community 相依套件與本機擴充，在乾淨的建置副本執行。先用 `git apply --check` 或 `patch --dry-run` 確認版本相容。各套件的同名補丁以該套件的根目錄為基準。

- bonfire_ui_common 的基準版本為 583fba94，包含 Ocean 發文按鈕、錯誤頁、表單驗證及表情符號語系。
- bonfire_ui_social 的基準版本為 9591797f，包含媒體、摘要和匯入來源的翻譯。
- bonfire_forums 與 bonfire_whatsapp 為選用的本機擴充。WhatsApp 補丁需要已提供 Bonfire.WhatsApp.Locale.tr/2 的版本。
- native.patch 以主程式為基準，使用 extensions/bonfire_ui_common、extensions/bonfire_ui_me 和 deps 下的其餘套件。此補丁會把 Gettext 預設語系設為 zh_TW，適用於繁中預覽。

從主程式根目錄套用到與測試站相同的目錄結構：

```sh
for app in bonfire_ui_common bonfire_ui_social bonfire_forums bonfire_whatsapp; do
  case "$app" in
    bonfire_ui_common) dir="extensions/$app" ;;
    *) dir="../$app" ;;
  esac
  patch -d "$dir" -p1 --dry-run < "support/ocean/$app.patch" || exit 1
done
patch -p1 --dry-run < support/ocean/native.patch || exit 1
for app in bonfire_ui_common bonfire_ui_social bonfire_forums bonfire_whatsapp; do
  case "$app" in
    bonfire_ui_common) dir="extensions/$app" ;;
    *) dir="../$app" ;;
  esac
  patch -d "$dir" -p1 < "support/ocean/$app.patch" || exit 1
done
patch -p1 < support/ocean/native.patch
```

將 runtime.extra.exs 的設定併入預覽環境的 runtime.exs。精簡建置時，請在 config/bonfire_common.exs 的編譯語系包含 zh_TW 與 zh-Hant，並在 config/ember.exs 啟用 zh_TW、zh-Hant 與 zh-Hant-TW。依專案建置流程重新編譯套件、主程式與前端資產，包含 build.emoji，再產生靜態資產摘要與發行版。local_migrations.exs 只供已還原的本機測試資料庫補齊 RSS、WhatsApp 與訂閱檢視表，執行前先核對已套用的遷移。

## 驗證

- `sh test/scripts/prepare_flavour_theme_test.sh` 測試主題建置。
- `python3 test/scripts/check_zh_tw.py` 需要 polib 與 GNU msgfmt。
- verify_native_zh_tw.exs、verify_extensions_zh_tw.exs 和 providers_zh_tw.exs 可在已啟動的測試發行版用 bin/bonfire rpc 搭配 Code.eval_file 執行。部分案例需要上述本機擴充。
- check_ssr_zh_tw.py 與瀏覽器腳本使用 localhost 的 4098 連接埠。瀏覽器測試需要 playwright-core、Chrome，以及登入後流程專用的 BONFIRE_TEST_PROFILE。請在獨立輸出目錄執行，避免公開測試截圖與站內資料。
- feeds_zh_tw.cjs 需指定 BONFIRE_DEMO_FEEDS=1，僅供空白測試閱讀器使用。它會建立並移除測試訂閱。公開來源測試不涵蓋私人 OAuth 授權、郵件或跨站投遞。
