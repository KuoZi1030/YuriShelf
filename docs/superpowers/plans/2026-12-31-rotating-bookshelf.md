# 旋轉書架（雙引擎 B+A＋展示數與重複填充選單）實作計畫

> **For agentic workers:** Native execution in current session following `executing-plans` discipline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在「百合書架」書架分頁新增第 3 種檢視模式「旋轉書架」（預設 SceneKit 真 3D 方案 B、可一鍵切換 SwiftUI 透視方案 A、含展示本數選單與重複填充開關、下方配純列表），並強化 `(原作)`／`全彩痛T`／`角川精品` 非書籍過濾，發佈 `v1.2.0`。

**Architecture:** 將旋轉書架核心數學（展示上限、重複填充循環席位、邊界停止、索引正規化）獨立於 `YuriShelfCore` 做完整 Swift Testing 驗證；UI 層以 `RotatingBookshelfView` 作為共同容器，動態切換 `SceneKitRotatingShelfView`（方案 B）與 `SwiftUIRotatingShelfView`（方案 A），下方共用檔案館風格純列表並完整相容系列分組與批量管理。

**Tech Stack:** Swift 5.9, SwiftUI, SceneKit, UIKit (`UIGraphicsImageRenderer`, `UIPanGestureRecognizer`), Swift Testing, XcodeGen, GitHub Actions macOS CI.

**Spec:** `docs/superpowers/specs/2026-12-31-rotating-bookshelf-design.md`

## Global Constraints
- 零第三方依賴（純 Apple 原生 Framework）。
- 繁體中文介面，深暖炭黑 `#141211` / `#1E1B19` ＋奶油白 `#F5F0E8` ＋低飽和玫瑰粉 `#C98C9B`。
- 尊重 `accessibilityReduceMotion`，且水平旋轉手勢絕不阻礙下方 `ScrollView` 垂直捲動。
- 所有設定（版面模式、引擎選擇、展示本數、重複填充）持久化於 `UserDefaults`。
- 版本號升至 `1.2.0`（build `23`），所有 commit 使用 `KuoZi1030 <204988313+KuoZi1030@users.noreply.github.com>`。

## Review Focus
- 藏書僅 1 本或 2 本時開啟「重複填充」：圓環不可出現相同 SwiftUI `ForEach` ID 衝突（須用 `slotID` 區分每個席位，而非 `book.id`）。
- 搜尋／篩選使結果縮減或清空時：`activeIndex` 自動安全校正，不可陣列越界閃退。
- 關閉「重複填充」於第 1 本或墊底最後 1 本按 `<`/`>` 或滑動：嚴格停在邊界且按鈕正確禁用。
- SceneKit 貼圖產生與非同步封面回填：不可阻塞主執行緒，且切換批量勾選／引擎時即時重繪角標與邊框。
- 375pt 手機寬度：工具列 3 格版面切換＋舞台右上角設定與引擎切換不擠壓、不溢出。

---

### Task 1: `YuriShelfCore` 旋轉書架數學模型、非書籍過濾強化與單元測試
**Files:**
- Create: `Packages/YuriShelfCore/Sources/YuriShelfCore/Domain/RotatingShelfModel.swift`
- Modify: `Packages/YuriShelfCore/Sources/YuriShelfCore/Parsing/NonBookFilter.swift`
- Modify: `Packages/YuriShelfCore/Sources/YuriShelfCore/Network/KingstoneScraper.swift`
- Create: `Packages/YuriShelfCore/Tests/YuriShelfCoreTests/RotatingShelfModelTests.swift`
- Modify: `Packages/YuriShelfCore/Tests/YuriShelfCoreTests/TitleNormalizerTests.swift`

- [ ] 實作 `RotatingShelfDisplayLimit`（`.five`, `.ten`, `.fifteen`, `.twenty`, `.all`）、`RotatingShelfSlot`（具唯一 `id = slotOffset`）、`RotatingShelfLayoutMath`（支援 `repeatFill: Bool` 循環補滿與邊界停止）。
- [ ] 強化 `NonBookFilter`（新增 `(原作)`、`（原作）`、`痛t`、`痛包`、`御守`、`後背包`、`束口`、`角川精品`、`精品`、服飾尺寸 `(S)/(M)/(L)/(XL)/(F)` 等）與 `KingstoneScraper` 出版社/作者 `角川精品` 過濾。
- [ ] 撰寫 `RotatingShelfModelTests.swift` 與擴充 `TitleNormalizerTests.swift` 驗證所有邊界與非書籍過濾案例。

### Task 2: 方案 B（SceneKit 真 3D 實體書盒圓環）與高解析書脊／封面貼圖繪製
**Files:**
- Create: `YuriShelfApp/Features/Bookshelf/SceneKitRotatingShelfView.swift`

- [ ] 建立 `BookSlabTextureRenderer`（使用 `UIGraphicsImageRenderer` 繪製高解析直排繁中書脊貼圖與檔案館封面框貼圖，含 `NO.001`、封面圖、ISBN／集數、焦點玫瑰粉框線與批量勾選角標）。
- [ ] 建立 `SceneKitRotatingShelfView: UIViewRepresentable`：透視攝影機、柔光三點照明、環形 `SCNBox` 實體書盒節點池、中心焦點書上浮動畫、水平主導 `UIPanGestureRecognizer`（透過 `gestureRecognizerShouldBegin` 確保垂直滑動交還 `ScrollView`）、點擊 `hitTest`（點側邊轉正面、點正面開啟詳情或勾選）、與非同步遠端封面回填。

### Task 3: 方案 A（SwiftUI 2.5D 透視書盒圓環）
**Files:**
- Create: `YuriShelfApp/Features/Bookshelf/SwiftUIRotatingShelfView.swift`

- [ ] 建立 `SwiftUIRotatingShelfView`：純 SwiftUI 檔案館立體書盒（左側直排繁中書脊＋編號＋底圓點、右側 `NO.001` 封面框共用 `BookCoverView`、批量勾選角標）、橢圓 3D 透視排布與 painter's `zIndex`、焦點上浮、水平主導 `DragGesture`（含未開重複填充時之邊界阻尼）、以及尊重 `accessibilityReduceMotion`。

### Task 4: 旋轉書架主容器、設定選單、純列表與 `BookshelfView`／`AppEnvironment` 串接
**Files:**
- Create: `YuriShelfApp/Features/Bookshelf/RotatingBookshelfView.swift`
- Modify: `YuriShelfApp/App/AppEnvironment.swift`
- Modify: `YuriShelfApp/Features/Bookshelf/BookshelfView.swift`
- Modify: `YuriShelfApp/Features/ToBuy/ToBuyView.swift`
- Modify: `project.yml`

- [ ] 於 `AppEnvironment` 新增 `ShelfLayoutMode.rotating`、`RotatingShelfEngine`（預設 `.sceneKit3D`）、`rotatingDisplayLimit`（預設 `.ten`）、`rotatingRepeatFill`（預設 `true`），全數持久化至 `UserDefaults`。
- [ ] 於 `RotatingBookshelfView` 組合：極細格紋舞台背景、右上角 `3D 實體 / 簡約透視` 切換膠囊與設定選單（展示本數＋重複填充開關）、焦點書資訊列（含 `↗` 詳情鍵與 `< 01 / N >` 控制）、以及下方 `02 / ARCHIVE INDEX` 純列表（相容全部／系列分組與批量管理）。
- [ ] 於 `BookshelfView` 工具列新增第 3 顆版面按鈕（`view.3d`），調整單格寬度確保 375pt 螢幕不溢出；升級 `ToBuyView` 快取版本至 `3`、`project.yml` 版本至 `1.2.0`（build `23`）。

### Task 5: GitHub PR、macOS CI 實測驗證、合併並發佈 `v1.2.0` + SideStore 同步
- [ ] 推送分支 `feat/v1.2.0-rotating-bookshelf` 並建立 PR，等待 macOS CI 跑完所有 Swift Testing 與 Xcode Release IPA 打包。
- [ ] Squash 合併進 `main`，確認自動發佈 `YuriShelf v1.2.0` Release 與同步 `source.json` 至 `1.2.0`。
