#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_FILE="$SCRIPT_DIR/MetroReloader.swift"
ICON_SCRIPT="$SCRIPT_DIR/generate_icon.swift"
ICON_FILE="$SCRIPT_DIR/AppIcon.icns"

if [[ ! -f "$SOURCE_FILE" ]]; then
  echo "错误：未找到源码文件 $SOURCE_FILE" >&2
  exit 1
fi

if ! command -v swiftc >/dev/null 2>&1; then
  echo "错误：未检测到 swiftc。请先运行以下命令安装 Command Line Tools 后重试：" >&2
  echo "  xcode-select --install" >&2
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" && "$ARCH" != "x86_64" ]]; then
  echo "错误：不支持的架构 $ARCH" >&2
  exit 1
fi

INSTALL_BASE="${INSTALL_DIR:-/Applications}"
if [[ ! -w "$INSTALL_BASE" ]]; then
  INSTALL_BASE="$HOME/Applications"
  mkdir -p "$INSTALL_BASE"
fi

APP_PATH="$INSTALL_BASE/MetroReloader.app"
SDK_VERSION="$(xcrun --show-sdk-version 2>/dev/null || echo "14.0")"
SDK_MAJOR="${SDK_VERSION%%.*}"

SWIFT_FLAGS=(
  -O
  -target "${ARCH}-apple-macosx14.0"
  -framework AppKit
  -framework SwiftUI
  -framework Combine
)

if [[ "$SDK_MAJOR" =~ ^[0-9]+$ ]] && (( SDK_MAJOR >= 26 )); then
  SWIFT_FLAGS+=(-DLIQUID_GLASS_SDK)
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "正在为 ${ARCH} 编译 MetroReloader (SDK ${SDK_VERSION})..."
pkill -x MetroReloader >/dev/null 2>&1 || true

STAGE_APP="$TMP_DIR/MetroReloader.app"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

swiftc \
  "${SWIFT_FLAGS[@]}" \
  -module-cache-path "$TMP_DIR/module-cache" \
  "$SOURCE_FILE" \
  -o "$STAGE_APP/Contents/MacOS/MetroReloader"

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
  swift -module-cache-path "$TMP_DIR/module-cache" "$ICON_SCRIPT" "$STAGE_APP/Contents/Resources/AppIcon.icns"
elif [[ -f "$ICON_FILE" ]]; then
  cp "$ICON_FILE" "$STAGE_APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --deep --sign - "$STAGE_APP" >/dev/null 2>&1 || true

rm -rf "$APP_PATH"
mv "$STAGE_APP" "$APP_PATH"
xattr -dr com.apple.quarantine "$APP_PATH" >/dev/null 2>&1 || true

echo "安装完成：$APP_PATH"
if [[ "${NO_LAUNCH:-0}" != "1" ]]; then
  open "$APP_PATH"
fi
