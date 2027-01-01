# 百合書架（YuriShelf）iPhone 安裝與側載指南

> 系統需求：**iOS 17.0 以上**之 iPhone 裝置。  
> 本 App 完全離線於本機運作，支援免費 Apple ID 側載，不需越獄。

---

## 方式一：透過 SideStore / AltStore 加入官方更新源（最推薦，支援一鍵更新）

加入官方來源後，日後每次推出新版本都可以直接在 SideStore / AltStore 內一鍵更新，**書庫資料與本機封面會完整保留**。

### 1. 前置準備
1. 在 iPhone 上先安裝並登入 **[SideStore](https://sidestore.io/)**（推薦，免連電腦續簽）或 **[AltStore](https://altstore.io/)**。
2. 確認 iPhone 已開啟開發者模式：`設定` → `隱私權與安全性` → `開發者模式`。

### 2. 加入百合書架官方更新源
- **一鍵開啟（iPhone 瀏覽器點擊）**：
  - SideStore：`sidestore://source?url=https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json`
- **或手動貼上來源網址**：
  1. 開啟 **SideStore**（或 AltStore）→ 切至 **Sources** 分頁 → 點右上角 **`+`**。
  2. 貼上以下網址並加入：
     ```text
     https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json
     ```
  3. 在來源列表中找到 **百合書架（YuriShelf）**，點擊 **FREE / GET** 即可安裝。

### 3. 安裝時的小工具（App Extensions）提示
安裝過程若詢問是否保留 **App Extensions（桌面小工具 Widget）**：
- **建議選擇 Keep App Extensions**：即可使用小／中／大三種桌面書架小工具（主 App + Widget 共佔免費 Apple ID 10 個 App ID 名額中的 2 個）。
- 若 App ID 名額已滿，也可選擇移除 Extension，主 App 仍會自動切換至本機儲存正常運作，不會閃退。

> **續簽提醒**：若使用免費個人 Apple ID，請每 7 天於 SideStore / AltStore 點一次 **Refresh All** 續簽（不會影響書庫資料）。

---

## 方式二：直接下載 GitHub Releases 的 `.ipa` 手動側載

如果您使用其他簽名工具（如 Sideloadly、Feather、ESign 等），或不想加入更新源：

1. 前往本專案的 **[GitHub Releases 頁面](https://github.com/KuoZi1030/YuriShelf/releases/latest)**。
2. 下載最新版本的 **`YuriShelf-vX.X.X.ipa`**（免解壓縮）。
3. 透過 SideStore / AltStore（My Apps → 左上角 `+`）或您慣用的側載工具匯入安裝即可。

---

## 方式三：使用 Mac + Xcode 自行從原始碼編譯安裝

1. 下載本專案原始碼並於 Mac 終端機產生 Xcode 專案：
   ```bash
   brew install xcodegen
   xcodegen generate
   open YuriShelf.xcodeproj
   ```
2. 在 Xcode 左側選取專案，分別設定 **`YuriShelfApp`** 與 **`YuriShelfWidget`** 兩個 Target 的 **Signing & Capabilities**：
   - 勾選 **Automatically manage signing**，並選擇您的 Apple ID（Personal Team）。
   - 將 Bundle Identifier 改為您的唯一識別碼（例如 `com.yourname.yurishelf` 與 `com.yourname.yurishelf.widget`）。
   - 同步將兩個 Target 的 **App Groups** 與 Build Settings 的 `APP_GROUP_ID` 改為 `group.com.yourname.yurishelf`（兩邊一致即可共享小工具資料）。
3. 用傳輸線連接 iPhone，選擇目標裝置後按 **`⌘ + R`** 編譯安裝。
4. 首次啟動若跳出「不受信任的開發者」，請至 iPhone `設定` → `一般` → `VPN 與裝置管理` 信任該憑證。

### 本機打包未簽名 `.ipa` 指令（需 Xcode）

```bash
./scripts/build_ipa.sh
```

---

## 開發者測試指令

```bash
cd Packages/YuriShelfCore

# 執行核心離線單元測試（包含 6 組台灣 ISBN 回歸測試）
swift test --disable-xctest --enable-swift-testing

# 執行台灣書店即時連線驗證測試
RUN_LIVE_ISBN_TESTS=1 swift test --disable-xctest --enable-swift-testing
```
