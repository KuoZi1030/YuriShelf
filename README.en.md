<div align="center">

[繁體中文](README.md) · [简体中文](README.zh-CN.md) · **English** · [日本語](README.ja.md)

<br />

<img src="docs/screenshots/hero-banner.png" alt="YuriShelf Hero Banner" width="100%" />

<br />

# YuriShelf (百合書架)

**A native SwiftUI iOS personal bookshelf app crafted for Taiwanese Yuri manga & light novel collectors**

[![Latest Release](https://img.shields.io/github/v/release/KuoZi1030/YuriShelf?label=Release&color=C98C9B&style=flat-square)](https://github.com/KuoZi1030/YuriShelf/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B-3A2E33?style=flat-square&logo=apple&logoColor=white)](INSTALL_IPA.md)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift&logoColor=white)](#architecture--development)
[![SideStore](https://img.shields.io/badge/SideStore%20%2F%20AltStore-Auto%20Update-9A88C4?style=flat-square)](#quick-install)
[![License](https://img.shields.io/badge/License-Personal%20Use%20Only-6E6267?style=flat-square)](LICENSE)

[Quick Install](#-quick-install) · [Screenshots](#-screenshots) · [Features](#-key-features) · [Changelog](CHANGELOG.md) · [Discussions](https://github.com/KuoZi1030/YuriShelf/discussions)

</div>

---

## Overview

**YuriShelf** is an offline-first, native iOS 17+ SwiftUI collection manager tailored specifically for Traditional Chinese physical manga and light novels published in Taiwan (Kadokawa Taiwan, Tong Li, Chingwin, Ever Glory, Sharp Point, etc.).

Whether you are cataloging hundreds of volumes via barcode scanning, checking for duplicates before buying at a bookstore, managing your To-Buy list, or generating high-resolution shelf posters to share with friends, YuriShelf delivers a calm, refined experience in both Warm Charcoal Dark Mode and Cream Study Light Mode.

---

## 📸 Screenshots

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/01-bookshelf-dark.png" width="210" alt="Bookshelf List (Dark Rose)" /><br />
      <sub><b>Bookshelf List</b><br />Warm Charcoal × Rose</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/02-cover-wall-dark.png" width="210" alt="Series Cover Wall" /><br />
      <sub><b>Series Cover Wall</b><br />First-Press & Special Badges</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/03-book-detail.png" width="210" alt="Book Detail View" /><br />
      <sub><b>Book Detail</b><br />Ambient Glow & One-Tap ISBN Copy</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/04-price-summary.png" width="210" alt="Price Summary" /><br />
      <sub><b>Price Summary</b><br />Ratios & Series Breakdown</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/05-tobuy-list.png" width="210" alt="To-Buy List" /><br />
      <sub><b>To-Buy List</b><br />Check Off to Move to Shelf</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/06-purchase-check.png" width="210" alt="Purchase Check" /><br />
      <sub><b>Purchase Check</b><br />Avoid Duplicate Purchases</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/09-light-cover-wall.png" width="210" alt="Light Cream Study Theme" /><br />
      <sub><b>Light Cream Theme</b><br />Mist Lavender Accent</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/10-settings-themes.png" width="210" alt="System Settings & Themes" /><br />
      <sub><b>System Settings</b><br />Themes, 4 Languages & Fonts</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>View more screenshots (Batch Management, Showcase Poster & Multi-Language Fonts)</b></summary>
<br />
<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/07-batch-manage.png" width="210" alt="Batch Management" /><br />
      <sub><b>Batch Management</b><br />Drag-to-Select & Bulk Edit</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/08-showcase-poster.png" width="210" alt="Shelf Showcase Poster" /><br />
      <sub><b>Showcase Poster</b><br />3x High-Res Collection Export</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/11-ja-mincho-light.png" width="210" alt="Japanese Hiragino Mincho Light Sage" /><br />
      <sub><b>日本語 × Hiragino Mincho</b><br />Light Study × Sage</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/12-en-newyork-dark.png" width="210" alt="English New York Serif" /><br />
      <sub><b>English × New York</b><br />Warm Charcoal × Rose</sub>
    </td>
  </tr>
</table>
</details>

---

## ✨ Key Features

- **Flexible Bookshelf, 10 Sorts, Pinning & Tags**: Toggle All / Series Grouping and List / 2–4 Column Cover Wall with **10 sort orders** (date added, publication year, price, author, publisher, series size), **Pin to Top**, custom multi-select **tags**, and bookstore **purchase channel & date** tracking. Enjoy silky UIKit `UIPageViewController` horizontal book paging and fullscreen **1x–4x pinch-to-zoom** cover viewer.
- **Taiwan Bookstore ISBN & Batch Scanner**: Single scan, continuous batch scan (with laser sweep overlay & silent bookstore mode), photo barcode import, and manual entry. Built-in parsers for Kadokawa Taiwan, Kingstone, and Tcsb strip non-book merchandise, fix bookstore mojibake, and fetch covers, publication years & synopses.
- **To-Buy List & Purchase Check**: Track planned purchases with estimated totals and one-tap check-off directly into your library (with 4s undo). Search by title or scan ISBN in-store to see owned volumes, missing middle volumes, and swipe-right to add results to To-Buy.
- **Batch Management & Dual-Track Price Summary**: Left-edge vertical drag-to-select, per-series group select, batch edit (including paid price, year & channel), sorted delete confirmation, plus **Actual Paid vs. List Price** analytics with quick discount presets (79% / 85% / 90%) and automatic savings banner.
- **Layered Settings, 8×3 Color Themes & True Per-Language Fonts**: Cleanly organized Settings subpages with Dark / Light / Auto, **3 surface moods** (Warm Study, Pure OLED/White, Midnight) × **8 low-saturation accents**, instant **4-language switching**, and genuinely visible built-in typography (PingFang / Ming Serif / True Rounded CJK / Thin Light / Kaiti, Hiragino, SF Pro / New York / Georgia / SF Mono).
- **Showcase Posters, Backup & Widgets**: 3x shareable shelf posters, single-file JSON + covers backup/restore, and adaptive Small / Medium / Large **WidgetKit** home screen widgets.

---

## 📲 Quick Install

> Requirements: **iOS 17.0+** (sideloadable with a free Apple ID via SideStore / AltStore; no jailbreak required). Full instructions are in **[INSTALL_IPA.md](INSTALL_IPA.md)**.

### Option 1: SideStore / AltStore Auto-Updating Source (Recommended)
Open **SideStore** (or AltStore) → **Sources** → tap **`+`** and add:

```text
https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json
```

### Option 2: Direct `.ipa` Download
Download the latest `YuriShelf-vX.X.X.ipa` from **[GitHub Releases](https://github.com/KuoZi1030/YuriShelf/releases/latest)** and install via SideStore, AltStore, or Sideloadly.

---

## 🔒 Privacy & Local-First Design

- **100% Local Storage**: Your SQLite library and cover images stay strictly on your iPhone.
- **No Accounts, No Analytics, No Ads**: Zero telemetry or cloud collection tracking.
- **Transparent Network Requests**: Network access is only used when you look up an ISBN/title or fetch missing cover art & synopses from public Taiwanese bookstore pages.

---

## 🛠️ Architecture & Development

- **Tech Stack**: Swift 5.9+, SwiftUI, WidgetKit, VisionKit / AVFoundation, ImageIO thumbnail downsampling, SQLite3.
- **Run Core Unit Tests**:
  ```bash
  cd Packages/YuriShelfCore
  swift test --disable-xctest --enable-swift-testing
  ```

---

## 📄 Changelog & License

- See **[CHANGELOG.md](CHANGELOG.md)** for full release history.
- Source code and `.ipa` builds are provided for **personal, non-commercial use and study only** (All Rights Reserved). See **[LICENSE](LICENSE)** for details.
- Join **[Discussions](https://github.com/KuoZi1030/YuriShelf/discussions)** to share feedback or report bugs via **[Issues](https://github.com/KuoZi1030/YuriShelf/issues)**.
