<div align="center">

[繁體中文](README.md) · [简体中文](README.zh-CN.md) · [English](README.en.md) · **日本語**

<br />

<img src="docs/screenshots/hero-banner.png" alt="百合書架 YuriShelf Hero Banner" width="100%" />

<br />

# 百合書架（YuriShelf）

**台湾の百合漫画・ライトノベルコレクター向け ネイティブ SwiftUI iOS 蔵書管理アプリ**

[![Latest Release](https://img.shields.io/github/v/release/KuoZi1030/YuriShelf?label=Release&color=C98C9B&style=flat-square)](https://github.com/KuoZi1030/YuriShelf/releases/latest)
[![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B-3A2E33?style=flat-square&logo=apple&logoColor=white)](INSTALL_IPA.md)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift&logoColor=white)](#アーキテクチャ開発)
[![SideStore](https://img.shields.io/badge/SideStore%20%2F%20AltStore-Auto%20Update-9A88C4?style=flat-square)](#クイックインストール)
[![License](https://img.shields.io/badge/License-Personal%20Use%20Only-6E6267?style=flat-square)](LICENSE)

[クイックインストール](#-クイックインストール) · [スクリーンショット](#-スクリーンショット) · [主な機能](#-主な機能) · [更新履歴](CHANGELOG.md) · [ディスカッション](https://github.com/KuoZi1030/YuriShelf/discussions)

</div>

---

## 概要

**百合書架（YuriShelf）** は、台湾の繁体字中国語版コミックス・ライトノベル（台湾角川、東立、青文、長鴻、尖端など）の蔵書管理に特化したオフライン完結型のネイティブ iOS（SwiftUI）アプリです。

バーコード連続スキャンでの素早い蔵書登録、書店での重複購入チェック、購入予定リスト、高解像度の「本棚シェアポスター」出力まで、落ち着いたダーク＆ライトの 2 テーマと 4 種の低彩度アクセントカラーで快適に操作できます。

---

## 📸 スクリーンショット

<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/01-bookshelf-dark.png" width="210" alt="本棚リスト（ダーク・ローズ）" /><br />
      <sub><b>本棚リスト</b><br />ウォームチャコール × ローズ</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/02-cover-wall-dark.png" width="210" alt="シリーズ表紙ウォール" /><br />
      <sub><b>シリーズ表紙ウォール</b><br />初回限定・特装版バッジ</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/03-book-detail.png" width="210" alt="書籍詳細画面" /><br />
      <sub><b>書籍詳細</b><br />表紙グロウ＆ISBN ワンタップコピー</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/04-price-summary.png" width="210" alt="価格サマリー" /><br />
      <sub><b>価格サマリー</b><br />漫画・小説比率＆シリーズ集計</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/05-tobuy-list.png" width="210" alt="購入予定リスト" /><br />
      <sub><b>購入予定リスト</b><br />チェックで本棚へ自動移動</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/06-purchase-check.png" width="210" alt="購入前チェック" /><br />
      <sub><b>購入前チェック</b><br />重複購入・抜け巻を即確認</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/09-light-cover-wall.png" width="210" alt="ライトクリームテーマ" /><br />
      <sub><b>ライト書斎テーマ</b><br />ミストラベンダー</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/10-settings-themes.png" width="210" alt="システム設定" /><br />
      <sub><b>システム設定</b><br />テーマ・4言語＆フォント設定</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>その他の画面を見る（一括管理・ポスター・日本語／英語カスタムフォント）</b></summary>
<br />
<table align="center">
  <tr>
    <td align="center" width="25%">
      <img src="docs/screenshots/07-batch-manage.png" width="210" alt="一括管理モード" /><br />
      <sub><b>一括管理</b><br />左端スワイプ連続選択</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/08-showcase-poster.png" width="210" alt="本棚シェアポスター" /><br />
      <sub><b>本棚シェアポスター</b><br />3x 高解像度画像出力</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/11-ja-mincho-light.png" width="210" alt="日本語ヒラギノ明朝 × セージ" /><br />
      <sub><b>日本語 × ヒラギノ明朝</b><br />ライト書斎・セージ</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/screenshots/12-en-newyork-dark.png" width="210" alt="English New York セリフ体" /><br />
      <sub><b>English × New York</b><br />ダーク・ローズ</sub>
    </td>
  </tr>
</table>
</details>

---

## ✨ 主な機能

- **柔軟な本棚・10 種ソート・ピン留め＆タグ**：全件／シリーズ別表示、リスト／2〜4 列カバーウォール、**10 種類の並び替え**（追加日・出版年・価格・著者・出版社・巻数）、お気に入りの**ピン留め**、カスタムタグ、購入先・購入日記録を搭載。詳細画面は UIKit `UIPageViewController` による滑らかな横スワイプと**全画面 1x–4x 表紙ズーム**に対応。
- **台湾書店 ISBN スキャン＆連続登録**：単冊スキャン、連続バッチスキャン（レーザー演出＆サイレントモード対応）、写真読み取り、手動登録に対応。台湾角川・金石堂・墊腳石の書誌解析で表紙・出版年・あらすじを自動補完。
- **購入予定リスト＆購入前チェック**：購入予定の合計金額を自動計算し、チェック一つで本棚へ登録完了。書店でタイトル検索または ISBN スキャンすると所持済み・未所持・抜け巻を一目で確認可能。
- **一括管理＆実払価格サマリー**：左端ドラッグ連続選択、シリーズ一括選択、一括編集・確認付き削除に対応。定価と異なる**実払価格**（割引プリセット付）を記録でき、「実払／定価」切替や割引節約額の集計グラフも確認可能。
- **階層型設定・8×3 カラーテーマ・4 言語カスタムフォント**：すっきり整理された設定画面から、ダーク／ライト／自動、**3 種の背景トーン**（ウォーム／ピュア OLED・白／ミッドナイト）× **8 種の低彩度アクセント**、**4 言語即時切替**、視認性の高い言語別フォント（明朝・丸ゴシック・細字・楷書・New York 等）を自由に設定可能。
- **ポスター生成・バックアップ・ウィジェット**：3x 高解像度本棚ポスター、JSON＋表紙一括バックアップ＆復元、小・中・大 3 サイズの **WidgetKit** ホーム画面ウィジェットに対応。

---

## 📲 クイックインストール

> 対応環境：**iOS 17.0 以上**（無料 Apple ID による SideStore / AltStore サイドロード対応、脱獄不要）。詳しい手順は **[INSTALL_IPA.md](INSTALL_IPA.md)** をご覧ください。

### 方法 1：SideStore / AltStore 自動更新ソース（推奨）
**SideStore**（または AltStore）→ **Sources** → 右上の **`+`** から以下の URL を追加してください：

```text
https://raw.githubusercontent.com/KuoZi1030/YuriShelf/main/source.json
```

### 方法 2：`.ipa` を直接ダウンロードしてインストール
**[GitHub Releases](https://github.com/KuoZi1030/YuriShelf/releases/latest)** から最新の `YuriShelf-vX.X.X.ipa` をダウンロードし、SideStore・AltStore・Sideloadly 等でインストールしてください。

---

## 🔒 プライバシーとデータ保護

- **完全ローカル保存**：蔵書データ（SQLite）および表紙画像はすべて端末内にのみ保存されます。
- **アカウント不要・広告なし・追跡なし**：外部サーバーへの蔵書データ送信は一切行いません。

---

## 🛠️ アーキテクチャ・開発

- **技術スタック**：Swift 5.9+ / SwiftUI / WidgetKit / VisionKit / AVFoundation / ImageIO / SQLite3
- **コアユニットテスト実行**：
  ```bash
  cd Packages/YuriShelfCore
  swift test --disable-xctest --enable-swift-testing
  ```

---

## 📄 更新履歴・ライセンス

- 更新履歴は **[CHANGELOG.md](CHANGELOG.md)** をご参照ください。
- 本プロジェクトは**個人利用・学習目的のみ許可（All Rights Reserved）**となります。詳細は **[LICENSE](LICENSE)** をご確認ください。
- ご意見・ご感想は **[Discussions](https://github.com/KuoZi1030/YuriShelf/discussions)**、不具合報告は **[Issues](https://github.com/KuoZi1030/YuriShelf/issues)** へどうぞ。
