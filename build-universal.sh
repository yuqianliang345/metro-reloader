#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_FILE="$SCRIPT_DIR/MetroReloader.swift"
ICON_SCRIPT="$SCRIPT_DIR/generate_icon.swift"
ICON_FILE="$SCRIPT_DIR/AppIcon.icns"
OUT_DIR="${OUT_DIR:-$SCRIPT_DIR}"
APP_PATH="$OUT_DIR/MetroReloader.app"
ZIP_PATH="$OUT_DIR/MetroReloader-macOS-Universal.zip"

if [[ ! -f "$SOURCE_FILE" ]]; then
  echo "错误：未找到源码文件 $SOURCE_FILE" >&2
  exit 1
fi

SDK_VERSION="$(xcrun --show-sdk-version 2>/dev/null || echo "14.0")"
SDK_MAJOR="${SDK_VERSION%%.*}"

EXTRA_FLAGS=()
if [[ "$SDK_MAJOR" =~ ^[0-9]+$ ]] && (( SDK_MAJOR >= 26 )); then
  EXTRA_FLAGS+=(-DLIQUID_GLASS_SDK)
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "正在编译 Universal Binary (arm64 + x86_64, SDK ${SDK_VERSION})..."
swiftc \
  -O \
  -target arm64-apple-macosx14.0 \
  "${EXTRA_FLAGS[@]}" \
  -module-cache-path "$TMP_DIR/cache-arm64" \
  -framework AppKit -framework SwiftUI -framework Combine \
  "$SOURCE_FILE" \
  -o "$TMP_DIR/MetroReloader-arm64"

swiftc \
  -O \
  -target x86_64-apple-macosx14.0 \
  "${EXTRA_FLAGS[@]}" \
  -module-cache-path "$TMP_DIR/cache-x86_64" \
  -framework AppKit -framework SwiftUI -framework Combine \
  "$SOURCE_FILE" \
  -o "$TMP_DIR/MetroReloader-x86_64"

STAGE_APP="$TMP_DIR/MetroReloader.app"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

lipo -create \
  "$TMP_DIR/MetroReloader-arm64" \
  "$TMP_DIR/MetroReloader-x86_64" \
  -output "$STAGE_APP/Contents/MacOS/MetroReloader"

cat > "$STAGE_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>MetroReloader</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.ym.MetroReloader</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MetroReloader</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

if [[ -f "$ICON_SCRIPT" ]]; then
  swift -module-cache-path "$TMP_DIR/cache-icon" "$ICON_SCRIPT" "$STAGE_APP/Contents/Resources/AppIcon.icns"
elif [[ -f "$ICON_FILE" ]]; then
  cp "$ICON_FILE" "$STAGE_APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --deep --sign - "$STAGE_APP"
codesign --verify --deep --strict "$STAGE_APP"

rm -rf "$APP_PATH" "$ZIP_PATH"
mv "$STAGE_APP" "$APP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"

echo "Universal 构建完成："
lipo -info "$APP_PATH/Contents/MacOS/MetroReloader"
echo "产物：$APP_PATH"
echo "压缩包：$ZIP_PATH"
