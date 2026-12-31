# 百合書架（YuriShelf）iPhone 實機安裝與 IPA 側載指南

本專案支援以下三種方式安裝至您的 iPhone（需 iOS 17.0 以上）：

---

## 方式一：透過 GitHub Actions 雲端編譯 `.ipa`（無需本機安裝 Xcode）

若您手邊沒有安裝完整版 Xcode 的 Mac，可直接利用內建的 `.github/workflows/build-ipa.yml` 免費雲端建置：

1. 將整個 `YuriShelf` 資料夾推送至您的 GitHub 儲存庫（Private 或 Public 皆可）。
2. 前往 GitHub 儲存庫的 **Actions** 分頁，點選 **Build iOS IPA (YuriShelf)**。
3. 點擊 **Run workflow**（或每次 `push` 到 `main` 分支時會自動觸發）。
4. 等待約 3–5 分鐘編譯完成後，於該次執行的 **Artifacts** 區塊下載 **`YuriShelf-iOS-IPA`**，解壓縮即可取得 `YuriShelf-unsigned.ipa`。
5. 依照下方「方式二（AltStore / SideStore）」將此 `.ipa` 側載至 iPhone。

---

## 方式二：透過 AltStore 或 SideStore 側載 `.ipa` 到 iPhone（免費 Apple ID 可用）

1. 在 iPhone 上先安裝並登入 **SideStore** 或 **AltStore**（需先於 iPhone「設定 → 隱私權與安全性 → 開發者模式」開啟開發者模式）。
2. 將編譯好的 `YuriShelf.ipa`（或 `YuriShelf-unsigned.ipa`）傳送到 iPhone 的「檔案」App（AirDrop / iCloud Drive / 雲端下載皆可）。
3. 開啟 **SideStore**（或 **AltStore**），切換到 **My Apps** 分頁，點擊左上角 **`+`** 按鈕，選取該 `.ipa` 檔案。
4. 遇到詢問 **App Extensions（Widget 小工具）** 時：
   - 若免費 Apple ID 的 App ID 名額足夠（免費帳號每 7 天最多 10 個 App ID，主 App + Widget 共佔 2 個），請選擇 **Keep App Extensions**，即可同時使用主畫面小工具。
   - 若名額不足，也可選擇移除 Extension，主 App 仍會自動降級至本機儲存正常運作、不會閃退。
5. 等待簽名安裝完成，即可在桌面開啟 **百合書架**。
6. 若使用免費 Apple ID，記得每 7 天在 AltStore / SideStore 點一次 **Refresh All** 續簽（資料與 SQLite 書庫會完整保留）。

---

## 方式三：使用 Mac + Xcode 直接安裝到 iPhone

1. 在 Mac 上開啟 **`YuriShelf.xcodeproj`**（若尚未產生或修改過 `project.yml`，可先執行 `brew install xcodegen && xcodegen generate`）。
2. 點選左側最上層 `YuriShelf` 專案，分別檢查 **`YuriShelfApp`** 與 **`YuriShelfWidget`** 兩個 Target 的 **Signing & Capabilities**：
   - 勾選 **Automatically manage signing**，**Team** 選擇您的免費個人 Apple ID（Personal Team）。
   - 將 Bundle Identifier 改為全球唯一值（例如 `com.yourname.yurishelf` 與 `com.yourname.yurishelf.widget`）。
   - 同步將兩個 Target 的 **App Groups** 與 Build Settings 中的 `APP_GROUP_ID` 改為 `group.com.yourname.yurishelf`（兩邊保持一致即可共享小工具資料）。
3. 用 USB 傳輸線連接 iPhone，在 Xcode 頂部裝置選單選擇您的 iPhone，按下 **`⌘ + R`** 即可編譯並安裝。
4. 首次開啟若顯示「不受信任的開發者」，請前往 iPhone「設定 → 一般 → VPN 與裝置管理」點擊您的 Apple ID 選擇**信任**。

### 本機一鍵產出 `.ipa` 指令（需已安裝 Xcode）

```bash
# 產出未簽名 .ipa（供 AltStore / SideStore 簽名安裝）
./scripts/build_ipa.sh

# 或指定個人 Team ID 簽名編譯
DEVELOPMENT_TEAM=您的TeamID BUNDLE_ID=com.yourname.yurishelf ./scripts/build_ipa.sh
```

---

## 核心測試驗證指令（無需 Xcode，僅需 Swift Command Line Tools）

```bash
cd Packages/YuriShelfCore

# 執行全部離線單元測試與 6 組 ISBN 回歸測試
swift test --disable-xctest --enable-swift-testing

# 執行含台灣書店真實連線的 6 組 ISBN 實網驗證
RUN_LIVE_ISBN_TESTS=1 swift test --disable-xctest --enable-swift-testing
```
