<div align="center">

**繁體中文** · [简体中文](README.zh-CN.md) · [English](README.en.md) · [日本語](README.ja.md)

<br />

<img src="docs/screenshots/hero-banner.png" alt="百合書架 YuriShelf Hero Banner" width="100%" />

<br />

# 百合書架（YuriShelf）

**專為台灣百合漫畫與輕小說收藏打造的原生 iOS 個人書庫管理 App**

[![Latest Release](https://img.shields.io/github/v/release/KuoZi1030/YuriShelf?label=Release&color=C98C9B&style=flat-square)](https://github.com/KuoZi1030/YuriShelf/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B-3A2E33?style=flat-square&logo=apple&logoColor=white)](INSTALL_IPA.md)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift&logoColor=white)](#技術架構與開發)
[![SideStore](https://img.shields.io/badge/SideStore%20%2F%20AltStore-Auto%20Update-9A88C4?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-Personal%20Use%20Only-6E6267?style=flat-square)](LICENSE)

[快速安裝](#-快速安裝) · [畫面演示](#-畫面演示) · [核心功能](#-核心功能) · [更新日誌](CHANGELOG.md) · [問題回報與交流](https://github.com/KuoZi1030/YuriShelf/discussions)

</div>

---

## 簡介

**百合書架（YuriShelf）** 是一款以 SwiftUI 打造的原生 iOS 離線藏書管理 App，針對台灣繁體中文實體書市場（台灣角川、東立、青文、長鴻、尖端等出版社）量身設計。

不論是在家清點滿櫃藏書、逛書店前確認「這集我買了嗎」、記錄待買清單，或是一鍵產出高畫質「曬書架」藏書海報，都能以低飽和溫潤的深淺雙主題介面流暢完成。

---

## 📸 畫面演示

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/01-bookshelf-dark.png" width="210" alt="書架清單（深色玫瑰粉）" /><br />
      <sub><b>書架清單</b><br />深暖炭灰 × 玫瑰粉</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/02-cover-wall-dark.png" width="210" alt="系列封面牆" /><br />
      <sub><b>系列封面牆</b><br />首刷限定／特裝角標</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/03-book-detail.png" width="210" alt="書籍詳情頁" /><br />
      <sub><b>書籍詳情頁</b><br />封面氛圍光＋一鍵複製 ISBN</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/04-price-summary.png" width="210" alt="價格整理" /><br />
      <sub><b>價格整理</b><br />漫畫小說占比＆系列比例條</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/05-tobuy-list.png" width="210" alt="待買清單" /><br />
      <sub><b>待買清單</b><br />勾選圓圈一鍵移入書架</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/06-purchase-check.png" width="210" alt="購買檢查" /><br />
      <sub><b>購買檢查</b><br />逛書店查重防踩雷</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/09-light-cover-wall.png" width="210" alt="淺色奶油書房" /><br />
      <sub><b>淺色奶油書房</b><br />霧紫薰衣草強調色</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/10-settings-themes.png" width="210" alt="系統設定與主題" /><br />
      <sub><b>系統設定</b><br />深淺主題・四語與自訂字體</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展開查看更多功能畫面（批量管理、曬書架分享圖、日文／英文自訂字體）</b></summary>
<br />
<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/07-batch-manage.png" width="210" alt="批量管理模式" /><br />
      <sub><b>批量管理</b><br />左側滑選連勾與整組勾選</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/08-showcase-poster.png" width="210" alt="曬書架分享圖" /><br />
      <sub><b>曬書架分享圖</b><br />3x 高畫質藏書海報</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/11-ja-mincho-light.png" width="210" alt="日文ヒラギノ明朝 × 鼠尾草綠" /><br />
      <sub><b>日本語 × ヒラギノ明朝</b><br />淺色書房・鼠尾草綠</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/12-en-newyork-dark.png" width="210" alt="英文 New York 襯線字體" /><br />
      <sub><b>English × New York</b><br />深色暖炭灰・玫瑰粉</sub>
    </td>
  </tr>
</table>
</details>

---

## ✨ 核心功能

### 📚 個人書架管理
- **多元檢視與 10 種排序**：支援**全部／系列分組**（同名漫畫與小說自動分開、支援單組收合展開）、**清單／2・3・4 欄封面牆**，以及入書架時間、出版年份、價格、作者、出版社、系列冊數等 **10 種排序**。
- **置頂收藏與自訂標籤**：支援一鍵**置頂書籍**（置頂書目與系列永遠浮頂）、多選自訂標籤（`#神作`、`#待拆封`、`#絕版` 等，支援篩選與搜尋）以及**購入通路／購入日期**紀錄。
- **自訂顯示欄位**：右上角欄位開關可自由決定書架是否顯示 ISBN、類型標籤、作者、出版社、版本與價格；首刷限定版／特裝版自動呈現玫瑰金角標。
- **直覺手勢操作**：書架清單右滑編輯、左滑快速移除（附 4 秒防誤刪復原，可於設定開關）；長按任一書籍開啟原生 **Context Menu** 預覽卡片與快速操作（置頂、複製書名／ISBN、將下一集加入待買、編輯、移除）。
- **雜誌級原生詳情翻頁與高清封面放大**：採 UIKit 原生 `UIPageViewController` 流暢水平翻閱上下本、封面動態柔霧氛圍光、點擊封面可**全螢幕 1x–4x 雙指縮放**、一鍵複製 ISBN 與完整內容簡介。

### 📷 台灣書店 ISBN 掃描與批次入庫
- 支援**單獨掃描**、**批次連續掃描**（粉框灰罩＋雷射掃描動畫＋實體書店靜音模式）、**相簿照片辨識**與**手動添加**。
- 內建台灣書店書目解析（台灣角川、金石堂、墊腳石），自動過濾非書籍商品、正規化系列名與集數、清理書商作者亂碼，並自動補齊封面、出版年份與內容簡介。

### 🛍️ 待買清單 ＆ 🛡️ 購買檢查
- **待買清單**：以掃碼或手動輕鬆管理待買書籍，即時顯示預估總金額；買回家後點擊左側空心圓即可直接「勾選入庫」移至個人書架（附 4 秒復原）。
- **購買檢查**：逛實體書店前輸入書名或掃描條碼，立即判斷「已經有了／還沒有這本」，同步提示同系列已擁有與中間缺集，並支援查詢結果右滑快速加入待買與最近查詢紀錄。

### ⚡ 批量管理 ＆ 💰 價格整理（定價 × 實付價）
- **批量管理**：相容清單／封面牆與全部／系列分組；支援**滑動左側區域快速連選多本**、系列整組勾選、批量編輯欄位（含實付價、出版年份與購入通路），以及依集數排序清單二次確認的批量刪除。
- **雙軌價格整理**：支援記錄每本書的非原價**手動實付價**（含 79 折／85 折／9 折／同定價快選），並於價格整理一鍵切換**「依實付花費／依定價」**，自動計算相較定價省下金額、平均單本價、漫畫／小說占比條與系列／出版社比例條。

### 🎨 分層系統設定、8×3 配色、四語真字體、曬書海報與桌面小工具
- **分層系統設定 × 8 款強調色 × 3 款底色氛圍**：設定主頁清爽分層，提供深色／淺色／自動，自由搭配 **3 款底色**（溫潤書房／極簡純粹 OLED・純白／靜謐暮色）與 **8 款低飽和強調色**（玫瑰粉／霧紫薰衣草／鼠尾草綠／暖奶茶金／海霧藍／赤陶琥珀／山茶梅紅／暮影銀灰）。
- **四語即時切換 × 真正有感的各語言獨立字體**：App 內支援**繁體中文／简体中文／English／日本語**免重啟切換，採用原廠高辨識度系統字體（繁簡中系統黑體／明朝宋體／溫潤真圓體／纖細文青／書法楷體、日文ヒラギノ角ゴ／明朝／丸ゴ、英文 SF Pro／New York／Avenir Next／Georgia／SF Mono）與即時預覽。
- **曬書架分享圖**：一鍵生成 3x 高畫質個人藏書封面牆海報，支援自訂標題、篩選範圍與多款海報配色。
- **完整備份與還原**：可將整套書庫資料與本機封面打包成單一備份檔匯出，換機或重裝無痛還原（支援合併或覆蓋模式）。
- **主畫面小工具（WidgetKit）**：提供小／中／大三種尺寸，深淺色自適應並展示近期收藏封面。

---

## 📲 快速安裝

> 需求：**iOS 17.0+**（支援免費 Apple ID 透過 SideStore / AltStore 側載，不需越獄）。詳細圖文步驟請見 **[INSTALL_IPA.md](INSTALL_IPA.md)**。

### 方法一：SideStore / AltStore 自動更新源（推薦）
開啟 **SideStore**（或 AltStore）→ **Sources** → 點擊右上角 **`+`**，貼上以下官方來源網址：

```text
https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json
```

> 若使用 iPhone 瀏覽本頁，可直接點此嘗試喚起 SideStore：  
> `sidestore://source?url=https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json`

### 方法二：直接下載 `.ipa` 安裝
前往 **[GitHub Releases](https://github.com/KuoZi1030/YuriShelf/releases/latest)** 下載最新的 `YuriShelf-vX.X.X.ipa`，匯入 SideStore、AltStore、Sideloadly 等工具安裝即可。

---

## 🔒 隱私與資料安全

- **100% 本機離線儲存**：您的書庫資料庫（SQLite）與封面圖檔皆完全儲存於您自己的 iPhone 本機空間中。
- **零帳號、零追蹤、零廣告**：不需要登入任何帳號，不會上傳您的藏書清單或任何個人識別資訊。
- **網路用途透明**：僅於您主動查詢 ISBN／書名或補齊封面時，向台灣公開書店網頁取得公開書目資訊。

---

## 🛠️ 技術架構與開發

- **開發語言與框架**：Swift 5.9+、SwiftUI、WidgetKit、VisionKit / AVFoundation、ImageIO、SQLite3
- **專案結構**：
  ```text
  YuriShelf/
  ├── Packages/YuriShelfCore/   # 核心解析、台灣書店查詢、ISBN 正規化、SQLite 與備份引擎（附單元測試）
  ├── YuriShelfApp/             # 原生 SwiftUI App（設計系統、各功能頁、掃碼器與設定中心）
  ├── YuriShelfWidget/          # WidgetKit 主畫面三尺寸小工具
  ├── YuriShelfUITests/         # iOS 模擬器深淺色 UI 自動化巡檢測試
  ├── project.yml               # XcodeGen 專案設定檔
  └── source.json               # SideStore / AltStore 自動同步更新源
  ```
- **執行核心測試**：
  ```bash
  cd Packages/YuriShelfCore
  swift test --disable-xctest --enable-swift-testing
  ```

---

## 📄 版本歷程與授權

- 完整版本變更請參考 **[CHANGELOG.md](CHANGELOG.md)**。
- 本專案採個人非商業使用授權（All Rights Reserved），詳細條款請見 **[LICENSE](LICENSE)**。
- 歡迎到 **[Discussions](https://github.com/KuoZi1030/YuriShelf/discussions)** 交流心得或曬書，遇到問題請至 **[Issues](https://github.com/KuoZi1030/YuriShelf/issues)** 回報。
