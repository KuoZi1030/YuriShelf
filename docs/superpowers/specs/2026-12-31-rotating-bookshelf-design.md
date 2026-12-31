# 旋轉書架（第 3 種書架檢視模式）設計規格書

- **版本**：`v1.2.0`
- **日期**：2026-12-31
- **範圍**：於現有「百合書架」App 書架分頁新增第 3 種檢視模式「旋轉書架」，並同時內建 **方案 B（SceneKit 真 3D，預設）** 與 **方案 A（SwiftUI 2.5D 透視，一鍵切換備案）**，提供 **展示本數選單（5/10/15/20/全部）** 與 **重複填充（墊底循環輪迴）開關**；附帶強化非書籍周邊過濾（攔截 `全彩痛T`／`角川精品`／`(原作)` 周邊）。

---

## 1. 目標與非目標

### 目標
1. **上方 3D 旋轉書架主舞台**：還原檔案館風格的立體書盒圓環——左側直排繁中書脊（編號＋直排書名＋底圓點）、右側封面框（`NO.001`＋封面＋ISBN／集數）、正中央焦點書向上浮起突出、左右拖曳旋轉（帶慣性吸附與觸覺回饋）、焦點資訊列（書名、作者・出版社、`↗` 詳情入口）與 `< 01 / N >` 切換控制。
2. **雙引擎即時切換（預設 B、隨時可切 A）**：
   - **方案 B（`3D 實體`，預設）**：原生 `SceneKit`（`SCNView`）真 3D 實體書盒圓環，提供真實 3D 攝影機、立體書脊厚度、空間遮擋與柔光立體陰影。
   - **方案 A（`簡約透視`，備案）**：純 `SwiftUI` 2.5D 透視書盒圓環，共用原生 `BookCoverView` 與高銳利度 Retina 文字排版。
   - 兩者透過舞台右上角低調膠囊開關即時切換，持久化記憶，無需重新編譯即可對比或退回。
3. **下方純列表（Archive Index）**：向下捲動即呈現極簡純列表（封面縮圖＋編號／ISBN＋粗體書名＋作者・出版社＋右側 `>`），並與現有搜尋、篩選、全部／系列分組與批量管理 100% 相容。
4. **附帶資料淨化**：將 `(原作)`、`全彩痛T`、`御守`、`束口後背包`、`角川精品` 等偷混於 `201` 書籍編號中的動漫周邊納入 `NonBookFilter` 與金石堂解析過濾。

### 非目標與限制
- 不新增任何第三方套件（維持純 Apple 原生 `SwiftUI` + `SceneKit` + `UIKit` + `YuriShelfCore`）。
- 維持深暖炭黑（`#141211` / `#1E1B19`）＋奶油白（`#F5F0E8`）＋低飽和玫瑰粉（`#C98C9B`）視覺系統與繁體中文介面。
- 不新增閱讀狀態欄位，不破壞既有「清單」「封面牆」與批量管理流程。
- 垂直捲動至下方純列表時，上方 3D 拖曳手勢絕不可搶走垂直滑動（僅水平主導位移才觸發旋轉）。

---

## 2. 方案對比與決策

| 面向 | 方案 B：SceneKit 真 3D（預設） | 方案 A：SwiftUI 2.5D 透視（一鍵備案） |
|---|---|---|
| 渲染技術 | `SCNView` + `SCNBox` 實體書盒網格 + 透視攝影機 | `ZStack` + `rotation3DEffect` + `BookCoverView` |
| 視覺優勢 | 真實 3D 體積、自然深度遮擋、立體書脊與側邊厚度 | Retina 直排書脊字極銳利、零貼圖繪製記憶體負擔 |
| 手勢協調 | `UIPanGestureRecognizer` 水平位移過濾，不干擾 `ScrollView` | 水平主導 `DragGesture`，零跨層橋接 |
| 使用者決策 | **預設啟用，直接體驗真 3D** | **同步實作並提供一鍵切換，反悔零成本** |

---

## 3. 架構與模組劃分

### 3.1 `YuriShelfCore`（純邏輯、100% 單元測試覆蓋）
- **新增** `Packages/YuriShelfCore/Sources/YuriShelfCore/Domain/RotatingShelfModel.swift`：
  - `RotatingShelfDisplayLimit`：`count(Int)`（5 / 10 / 15 / 20）與 `all`（全部展示），決定上方旋轉書架從目前可見書籍取幾本呈現。
  - `RotatingShelfSlot`：描述環形舞台上每一個可見書盒的位置資訊（`slotID`、`bookIndex`、`slotOffset`、`angleRadians`、`isActive`、`displayIndex` 如 `"01"`、`archiveCode` 如 `"NO.001"`、`depthScore`）。
  - `RotatingShelfLayoutMath`：
    - `carouselItems(from:limit:)`：依展示本數上限裁切或保留全部書籍。
    - `visibleSlots(totalCount:activeIndex:maxSlots:repeatFill:)`：
      - `repeatFill == true`：無論藏書多寡（只要 ≥ 1 本）皆填滿 `maxSlots`（預設 10 格，或 `min(totalCount, 10)` 當藏書達上限；當藏書少於 10 本時以 `0,1,2,0,1,2...` 循環填充圓環），且滑至墊底時無縫從第 1 本繼續輪迴。
      - `repeatFill == false`：僅呈現實際不重複的相鄰書籍席位（最多 `min(totalCount, maxSlots)`），到第 1 本與最後一本時停在邊界不輪迴。
    - `nextIndex(from:count:repeatFill:)`、`previousIndex(from:count:repeatFill:)`、`clampedIndex(_:count:)`。
- **修改** `Packages/YuriShelfCore/Sources/YuriShelfCore/Parsing/NonBookFilter.swift` 與 `KingstoneScraper.swift`：
  - 補充 `(原作)`、`（原作）`、`痛t`、`痛包`、`御守`、`後背包`、`束口`、`角川精品`、`精品`、`短t`、`長t`、`帽t`、`連帽`、`眼鏡布`、`應援扇`、`零錢包`、`飄帶` 等過濾規則，並在金石堂解析中同時檢查出版社／作者是否含 `角川精品`。
- **新增測試** `Packages/YuriShelfCore/Tests/YuriShelfCoreTests/RotatingShelfModelTests.swift`（覆蓋 0 本、1 本、3 本、10 本、60 本循環、篩選縮減 index 校正）與擴充 `TitleNormalizerTests.swift`（覆蓋 `全彩痛T (L)` 與 `(原作)` 周邊）。

### 3.2 `YuriShelfApp`（UI 與雙引擎實作）
- **修改** `YuriShelfApp/App/AppEnvironment.swift`：
  - `ShelfLayoutMode` 新增 `.rotating`。
  - 新增 `RotatingShelfEngine`（`.sceneKit3D` / `.swiftUI25D`，預設 `.sceneKit3D`，持久化至 `UserDefaults`）。
- **修改** `YuriShelfApp/Features/Bookshelf/BookshelfView.swift`：
  - 工具列版面分段控制器擴充為 3 格（清單 `list.bullet`／封面牆 `square.grid.2x2`／旋轉書架 `view.3d`），寬度微調為每格 `38pt`，確保 375pt 手機寬度絕不擠壓。
  - 當 `env.layoutMode == .rotating` 時渲染 `RotatingBookshelfView`（包含上方雙引擎旋轉舞台＋下方純列表，並完整支援 `全部`／`系列分組`、搜尋／篩選與批量管理）。
- **新增** `YuriShelfApp/Features/Bookshelf/RotatingBookshelfView.swift`：
  - 負責舞台容器、檔案館極細格紋背景、右上角 `3D 實體／簡約透視` 切換膠囊、焦點資訊列（`↗` 詳情按鈕）與 `< 01 / N >` 控制列、以及下方 `02 / ARCHIVE INDEX` 純列表（含系列分組與批量勾選支援）。
- **新增** `YuriShelfApp/Features/Bookshelf/SceneKitRotatingShelfView.swift`：
  - 方案 B：`UIViewRepresentable` 封裝 `SCNView`，建立 3D 書盒環形佈局、`UIGraphicsImageRenderer` 高解析書脊／封面貼圖產生器（含直排繁中書名、封面非同步回填、批量勾選角標、焦點上浮動畫、水平主導拖曳旋轉與點擊 `hitTest`）。
- **新增** `YuriShelfApp/Features/Bookshelf/SwiftUIRotatingShelfView.swift`：
  - 方案 A：純 SwiftUI 2.5D 立體書盒圓環（左側直排繁中書脊＋右側封面框＋中心浮起＋水平拖曳吸附＋點擊聚焦／開啟＋尊重 `accessibilityReduceMotion`）。
- **修改** `YuriShelfApp/Features/ToBuy/ToBuyView.swift` 與 `project.yml`：
  - `targetCacheVersion` 升至 `3` 自動清理舊的 `全彩痛T` 快取；版本號升至 `MARKETING_VERSION: "1.2.0"`、`CURRENT_PROJECT_VERSION: "23"`。

---

## 4. 驗收標準
1. 書架工具列可於「清單／封面牆／旋轉書架」三模式順滑切換且重啟後記憶狀態。
2. 旋轉書架預設以 **方案 B（SceneKit 真 3D）** 呈現，點舞台右上角可即時切到 **方案 A（SwiftUI 簡約透視）** 且同樣具備直排書脊、立體書盒、中心浮起與滑動旋轉。
3. 0 本、1 本、3 本、10 本以上藏書皆無破圖、無重複或越界當機；垂直捲動至下方純列表順暢不卡手勢。
4. 搜尋、篩選、全部／系列分組、批量管理（勾選、整組勾選、批量編輯／刪除）在旋轉書架下皆正常運作。
5. macOS CI 全部 Swift Testing 單元測試與 Xcode iOS Release `.ipa` 打包全綠，自動發佈 **`v1.2.0`** Release 並同步 SideStore `source.json`。
