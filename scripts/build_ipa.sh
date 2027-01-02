#!/usr/bin/env bash
set -euo pipefail

# 百合書架（YuriShelf）一鍵打包 .ipa 腳本
# 用法：
#   1) 產出未簽名 .ipa（供 AltStore / SideStore 自動簽名側載）：
#        ./scripts/build_ipa.sh
#   2) 使用個人免費 Apple ID / 開發者團隊簽名編譯：
#        DEVELOPMENT_TEAM=YOUR_TEAM_ID BUNDLE_ID=com.yourname.yurishelf ./scripts/build_ipa.sh

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

BUILD_DIR="$ROOT_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/YuriShelf.xcarchive"
PAYLOAD_DIR="$BUILD_DIR/Payload"
OUTPUT_IPA="${OUTPUT_IPA:-$BUILD_DIR/YuriShelf.ipa}"
DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
BUNDLE_ID="${BUNDLE_ID:-com.yurishelf.app}"
APP_GROUP_ID="${APP_GROUP_ID:-group.${BUNDLE_ID}}"
MARKETING_VERSION_OVERRIDE="${MARKETING_VERSION:-}"
BUILD_NUMBER_OVERRIDE="${BUILD_NUMBER:-}"

VERSION_ARGS=()
if [ -n "$MARKETING_VERSION_OVERRIDE" ]; then
  VERSION_ARGS+=("MARKETING_VERSION=$MARKETING_VERSION_OVERRIDE")
fi
if [ -n "$BUILD_NUMBER_OVERRIDE" ]; then
  VERSION_ARGS+=("CURRENT_PROJECT_VERSION=$BUILD_NUMBER_OVERRIDE")
fi

if ! command -v xcodebuild >/dev/null 2>&1 || ! xcodebuild -version >/dev/null 2>&1; then
  echo "❌ 找不到可用的 Xcode（xcodebuild）。請安裝 Xcode，或使用 GitHub Actions（.github/workflows/build-ipa.yml）雲端編譯 .ipa。"
  exit 1
fi

if [ -x "$ROOT_DIR/scripts/fetch_bundled_fonts.sh" ] || [ -f "$ROOT_DIR/scripts/fetch_bundled_fonts.sh" ]; then
  bash "$ROOT_DIR/scripts/fetch_bundled_fonts.sh"
fi

if [ ! -d "$ROOT_DIR/YuriShelf.xcodeproj" ]; then
  if command -v xcodegen >/dev/null 2>&1; then
    echo "⚙️  使用 xcodegen 產生 YuriShelf.xcodeproj..."
    xcodegen generate
  else
    echo "❌ 找不到 YuriShelf.xcodeproj 且未安裝 xcodegen（請先執行 brew install xcodegen）。"
    exit 1
  fi
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "🔨 開始編譯 YuriShelf.xcarchive..."

if [ -n "$DEVELOPMENT_TEAM" ]; then
  echo "🔐 使用個人／團隊簽名（Team ID: $DEVELOPMENT_TEAM, Bundle ID: $BUNDLE_ID）"
  xcodebuild archive \
    -project "$ROOT_DIR/YuriShelf.xcodeproj" \
    -scheme YuriShelf \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
    PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
    APP_GROUP_ID="$APP_GROUP_ID" \
    ${VERSION_ARGS[@]+"${VERSION_ARGS[@]}"} \
    -allowProvisioningUpdates
else
  echo "📦 產出未簽名 Payload .ipa（專供 AltStore / SideStore 側載簽名）"
  xcodebuild archive \
    -project "$ROOT_DIR/YuriShelf.xcodeproj" \
    -scheme YuriShelf \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    AD_HOC_CODE_SIGNING_ALLOWED=YES \
    APP_GROUP_ID="$APP_GROUP_ID" \
    ${VERSION_ARGS[@]+"${VERSION_ARGS[@]}"}
fi

APP_PATH="$ARCHIVE_PATH/Products/Applications/YuriShelf.app"
if [ ! -d "$APP_PATH" ]; then
  echo "❌ Archive 成功但找不到 YuriShelf.app：$APP_PATH"
  exit 1
fi

mkdir -p "$PAYLOAD_DIR"
cp -R "$APP_PATH" "$PAYLOAD_DIR/YuriShelf.app"

echo "🗜️  打包 .ipa 至 $OUTPUT_IPA..."
(
  cd "$BUILD_DIR"
  rm -f "$OUTPUT_IPA"
  zip -qry "$OUTPUT_IPA" Payload
)

echo "✅ 完成！.ipa 已產出：$OUTPUT_IPA"
echo "👉 可直接透過 AltStore / SideStore 匯入安裝至 iPhone（詳見 INSTALL_IPA.md）。"
