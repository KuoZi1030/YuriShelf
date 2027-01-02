#!/usr/bin/env bash
set -euo pipefail

# 下載並驗證百合書架（YuriShelf）所有 App 內建開源字體（100% SIL Open Font License 1.1）。
# 產出位置：YuriShelfApp/Resources/Fonts/*.ttf，於編譯階段直接打包進 YuriShelf.app/Fonts/。

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FONTS_DIR="$ROOT_DIR/YuriShelfApp/Resources/Fonts"
mkdir -p "$FONTS_DIR"

fetch_font() {
  local filename="$1"
  local url="$2"
  local target="$FONTS_DIR/$filename"

  if [ -s "$target" ] && [ "$(wc -c < "$target")" -gt 20000 ]; then
    echo "  ✓ 已快取：$filename"
    return 0
  fi

  echo "  ↓ 下載 $filename ..."
  curl -fsSL --retry 4 --retry-delay 2 -A "YuriShelf-FontFetcher/1.9.1" "$url" -o "${target}.tmp"
  local sz
  sz="$(wc -c < "${target}.tmp")"
  if [ "$sz" -lt 20000 ]; then
    echo "❌ 下載失敗（檔案過小 ${sz} bytes）：$filename"
    rm -f "${target}.tmp"
    exit 1
  fi
  mv "${target}.tmp" "$target"
}

echo "🔤 正在準備百合書架 App 自帶開源字體（19 檔，SIL OFL 1.1）..."

# 繁體中文（Traditional Chinese）
fetch_font "NotoSansTC-VF.ttf"          "https://github.com/google/fonts/raw/main/ofl/notosanstc/NotoSansTC%5Bwght%5D.ttf"
fetch_font "NotoSerifTC-VF.ttf"         "https://github.com/google/fonts/raw/main/ofl/notoseriftc/NotoSerifTC%5Bwght%5D.ttf"
fetch_font "jf-openhuninn-2.1.ttf"      "https://github.com/justfont/open-huninn-font/releases/download/v2.1/jf-openhuninn-2.1.ttf"
fetch_font "LXGWWenKaiTC-Regular.ttf"   "https://github.com/lxgw/LxgwWenKaiTC/releases/download/v1.511/LXGWWenKaiTC-Regular.ttf"

# 简体中文（Simplified Chinese）
fetch_font "NotoSansSC-VF.ttf"          "https://github.com/google/fonts/raw/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf"
fetch_font "NotoSerifSC-VF.ttf"         "https://github.com/google/fonts/raw/main/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf"
fetch_font "LXGWWenKaiLite-Regular.ttf" "https://github.com/lxgw/LxgwWenKai-Lite/releases/download/v1.511/LXGWWenKaiLite-Regular.ttf"

# 日本語（Japanese；Zen Maru Gothic 同步支援簡中圓體）
fetch_font "ZenKakuGothicNew-Regular.ttf" "https://github.com/google/fonts/raw/main/ofl/zenkakugothicnew/ZenKakuGothicNew-Regular.ttf"
fetch_font "ZenKakuGothicNew-Bold.ttf"    "https://github.com/google/fonts/raw/main/ofl/zenkakugothicnew/ZenKakuGothicNew-Bold.ttf"
fetch_font "ZenOldMincho-Regular.ttf"     "https://github.com/google/fonts/raw/main/ofl/zenoldmincho/ZenOldMincho-Regular.ttf"
fetch_font "ZenOldMincho-Bold.ttf"        "https://github.com/google/fonts/raw/main/ofl/zenoldmincho/ZenOldMincho-Bold.ttf"
fetch_font "ZenMaruGothic-Regular.ttf"    "https://github.com/google/fonts/raw/main/ofl/zenmarugothic/ZenMaruGothic-Regular.ttf"
fetch_font "ZenMaruGothic-Bold.ttf"       "https://github.com/google/fonts/raw/main/ofl/zenmarugothic/ZenMaruGothic-Bold.ttf"
fetch_font "KleeOne-Regular.ttf"          "https://github.com/google/fonts/raw/main/ofl/kleeone/KleeOne-Regular.ttf"

# English
fetch_font "Inter-VF.ttf"                 "https://github.com/google/fonts/raw/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf"
fetch_font "Lora-VF.ttf"                  "https://github.com/google/fonts/raw/main/ofl/lora/Lora%5Bwght%5D.ttf"
fetch_font "Nunito-VF.ttf"                "https://github.com/google/fonts/raw/main/ofl/nunito/Nunito%5Bwght%5D.ttf"
fetch_font "PlayfairDisplay-VF.ttf"       "https://github.com/google/fonts/raw/main/ofl/playfairdisplay/PlayfairDisplay%5Bwght%5D.ttf"
fetch_font "JetBrainsMono-VF.ttf"         "https://github.com/google/fonts/raw/main/ofl/jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf"

echo "✅ 全部 App 自帶字體已就緒：$(ls -1 "$FONTS_DIR"/*.ttf | wc -l | tr -d ' ') 個字體檔（$(du -sh "$FONTS_DIR" | awk '{print $1}')）"
