<div align="center">

[繁體中文](README.md) · **简体中文** · [English](README.en.md) · [日本語](README.ja.md)

<br />

<img src="docs/screenshots/hero-banner.png" alt="百合书架 YuriShelf Hero Banner" width="100%" />

<br />

# 百合书架（YuriShelf）

**专为台湾百合漫画与轻小说收藏打造的原生 iOS 个人书库管理 App**

[![Latest Release](https://img.shields.io/github/v/release/KuoZi1030/YuriShelf?label=Release&color=C98C9B&style=flat-square)](https://github.com/KuoZi1030/YuriShelf/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B-3A2E33?style=flat-square&logo=apple&logoColor=white)](INSTALL_IPA.md)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift&logoColor=white)](#技术架构与开发)
[![SideStore](https://img.shields.io/badge/SideStore%20%2F%20AltStore-Auto%20Update-9A88C4?style=flat-square)](#快速安装)
[![License](https://img.shields.io/badge/License-Personal%20Use%20Only-6E6267?style=flat-square)](LICENSE)

[快速安装](#-快速安装) · [界面演示](#-界面演示) · [核心功能](#-核心功能) · [更新日志](CHANGELOG.md) · [问题反馈与交流](https://github.com/KuoZi1030/YuriShelf/discussions)

</div>

---

## 简介

**百合书架（YuriShelf）** 是一款使用 SwiftUI 打造的原生 iOS 离线藏书管理 App，针对台湾繁体中文实体书市场（台湾角川、东立、青文、长鸿、尖端等出版社）深度适配。

无论是在家整理实体藏书、逛书店前查重防重复购买、维护待买清单，还是一键生成高清“晒书架”海报，都能在低饱和温润的深浅双主题界面中顺滑完成。

---

## 📸 界面演示

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/01-bookshelf-dark.png" width="210" alt="书架列表（深色玫瑰粉）" /><br />
      <sub><b>书架列表</b><br />深暖炭灰 × 玫瑰粉</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/02-cover-wall-dark.png" width="210" alt="系列封面墙" /><br />
      <sub><b>系列封面墙</b><br />首刷限定／特装角标</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/03-book-detail.png" width="210" alt="书籍详情页" /><br />
      <sub><b>书籍详情页</b><br />封面氛围光＋一键复制 ISBN</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/04-price-summary.png" width="210" alt="价格整理" /><br />
      <sub><b>价格整理</b><br />漫画小说占比＆系列比例条</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/05-tobuy-list.png" width="210" alt="待买清单" /><br />
      <sub><b>待买清单</b><br />勾选圆圈一键移入书架</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/06-purchase-check.png" width="210" alt="购买检查" /><br />
      <sub><b>购买检查</b><br />逛书店查重防买重</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/09-light-cover-wall.png" width="210" alt="浅色奶油书房" /><br />
      <sub><b>浅色奶油书房</b><br />雾紫薰衣草强调色</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/10-settings-themes.png" width="210" alt="系统设置与主题" /><br />
      <sub><b>系统设置</b><br />深浅主题・四语与自定义字体</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展开查看更多界面（批量管理、晒书架分享图、日文／英文自定义字体）</b></summary>
<br />
<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/07-batch-manage.png" width="210" alt="批量管理模式" /><br />
      <sub><b>批量管理</b><br />左侧滑动连选与整组勾选</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/08-showcase-poster.png" width="210" alt="晒书架分享图" /><br />
      <sub><b>晒书架分享图</b><br />3x 高清藏书海报</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/11-ja-mincho-light.png" width="210" alt="日文ヒラギノ明朝 × 鼠尾草绿" /><br />
      <sub><b>日本語 × ヒラギノ明朝</b><br />浅色书房・鼠尾草绿</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/12-en-newyork-dark.png" width="210" alt="英文 New York 衬线字体" /><br />
      <sub><b>English × New York</b><br />深色暖炭灰・玫瑰粉</sub>
    </td>
  </tr>
</table>
</details>

---

## ✨ 核心功能

### 📚 个人书架管理
- **多元视图与 10 种排序**：支持**全部／系列分组**（同名漫画与轻小说自动区分，支持按系列折叠展开）、**列表／2・3・4 列封面墙**，以及入库时间、出版年份、价格、作者、出版社、系列册数等 **10 种排序**。
- **置顶收藏、自定义标签与购入记录**：一键**置顶书籍**（永远浮顶）、多选自定义标签（支持筛选与搜索）以及购入渠道／购入日期记录。
- **杂志级原生翻页与全屏封面放大**：采用 UIKit 原生 `UIPageViewController` 丝滑横滑翻页、封面柔雾氛围光、点击封面**全屏 1x–4x 双指缩放**与一键复制 ISBN。

### 📷 台湾书店 ISBN 扫描与批量入库
- 支持**单本扫描**、**批量连续扫描**（粉框灰罩＋激光扫描动画＋实体书店静音模式）、**相册图片识别**与**手动添加**。
- 内置台湾书店书目解析（台湾角川、金石堂、垫脚石），自动过滤非书籍商品、规范系列名与卷数、清理作者乱码，并自动补齐高清封面、出版年份与简介。

### 🛍️ 待买清单 ＆ 🛡️ 购买检查
- **待买清单**：通过扫码或手动维护想买的书，实时汇总预估金额；买到手后点击左侧空心圆即可直接“勾选入库”转入个人书架（附 4 秒撤销）。
- **购买检查**：买书前输入书名或扫描条码，立即判断“已拥有／尚未拥有”，同步提示同系列已收卷数与中间缺卷，并支持结果右滑快速加入待买与历史搜索记录。

### ⚡ 批量管理 ＆ 💰 价格整理（定价 × 实付价）
- **批量管理**：兼容列表／封面墙与全部／系列分组；支持**滑动左侧区域快速连选多本**、系列整组勾选、批量编辑字段（含实付价、出版年份与购入渠道）及按卷数排序确认的批量删除。
- **双轨价格整理**：支持手动记录非原价**实付金额**（含 79 折／85 折／9 折／同定价快捷按钮），支持**按实付花费／按定价**切换与自动省钱统计。

### 🎨 分层系统设置、8×3 配色、四语真字体、晒书海报与桌面小组件
- **分层系统设置 × 8 款强调色 × 3 款底色氛围**：设置主页清爽分层，支持深色／浅色／跟随系统、**3 款底色**（温润书房／极简纯粹 OLED・纯白／静谧暮色）与 **8 款低饱和强调色**自由组合。
- **四语实时切换 × 真正可见的各语言独立字体**：App 内支持**繁體中文／简体中文／English／日本語**免重启切换，采用高辨识度内置系统字体（系统黑体／明朝宋体／温润真圆体／纤细文艺／书法楷体、ヒラギノ角ゴ／明朝／丸ゴ、SF Pro／New York／Georgia／SF Mono）与实时预览。
- **晒书架分享图**：一键导出 3x 高清个人藏书封面墙海报，支持自定义标题、筛选范围与多种海报配色。
- **完整备份与还原**：将全部书库数据与本地封面打包为单一备份文件，换机或重装无痛还原（支持合并或覆盖模式）。
- **桌面小组件（WidgetKit）**：支持小／中／大三种尺寸，深浅色自适应并展示近期收藏封面。

---

## 📲 快速安装

> 系统要求：**iOS 17.0+**（支持免费 Apple ID 通过 SideStore / AltStore 侧载，无需越狱）。详细安装说明请查看 **[INSTALL_IPA.md](INSTALL_IPA.md)**。

### 方式一：SideStore / AltStore 自动更新源（推荐）
打开 **SideStore**（或 AltStore）→ **Sources** → 点击右上角 **`+`**，粘贴官方源地址：

```text
https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json
```

### 方式二：直接下载 `.ipa` 安装
前往 **[GitHub Releases](https://github.com/KuoZi1030/YuriShelf/releases/latest)** 下载最新版 `YuriShelf-vX.X.X.ipa`，导入 SideStore、AltStore 或 Sideloadly 安装即可。

---

## 🔒 隐私与数据安全

- **100% 本地离线存储**：所有书库数据（SQLite）与封面图片仅存储在您本机 iPhone 中。
- **无账号、无追踪、无广告**：无需注册登录，不上传藏书清单或任何个人隐私数据。
- **网络访问透明**：仅在主动查询 ISBN／书名或补齐封面时访问台湾公开书店网页。

---

## 🛠️ 技术架构与开发

- **技术栈**：Swift 5.9+、SwiftUI、WidgetKit、VisionKit / AVFoundation、ImageIO、SQLite3
- **运行核心单元测试**：
  ```bash
  cd Packages/YuriShelfCore
  swift test --disable-xctest --enable-swift-testing
  ```

---

## 📄 更新日志与授权

- 完整版本记录请查阅 **[CHANGELOG.md](CHANGELOG.md)**。
- 本项目仅供个人学习与非商业自签使用（All Rights Reserved），详见 **[LICENSE](LICENSE)**。
- 欢迎前往 **[Discussions](https://github.com/KuoZi1030/YuriShelf/discussions)** 交流分享，遇到问题请至 **[Issues](https://github.com/KuoZi1030/YuriShelf/issues)** 反馈。
