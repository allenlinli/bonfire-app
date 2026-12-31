# Ocean

主題可在外觀設定選取。若要在預覽站預設使用 Ocean，請將 runtime.extra.exs 的設定併入 runtime.exs。

選用的動態牆發文按鈕適用於 bonfire_ui_common 583fba94。從主程式根目錄執行以下指令，再重建前端資產和主程式。若套件位於 deps，請調整路徑。

```sh
git -C extensions/bonfire_ui_common apply --check "$PWD/support/ocean/bonfire_ui_common.patch"
git -C extensions/bonfire_ui_common apply "$PWD/support/ocean/bonfire_ui_common.patch"
```

執行 `sh test/scripts/prepare_flavour_theme_test.sh` 驗證主題建置。
