#!/usr/bin/env bash
# Builds QwenBar.app for this Mac. QWEN_BAR_ARCHS="arm64 x86_64" makes a universal app.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${QWEN_BAR_OUTPUT_DIR:-/tmp/qwen-bar-build}"
APP_DIR="$OUT_DIR/QwenBar.app"

FLAGS=(--package-path "$ROOT_DIR" -c release)
for arch in ${QWEN_BAR_ARCHS:-}; do FLAGS+=(--arch "$arch"); done

mkdir -p "$OUT_DIR"
swift build "${FLAGS[@]}"

BIN_DIR="$(swift build "${FLAGS[@]}" --show-bin-path)"
BIN_PATH="$BIN_DIR/QwenBar"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/QwenBar"
cp -R "$ROOT_DIR"/Localization/*.lproj "$APP_DIR/Contents/Resources/"

cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleName</key><string>QwenBar</string>
    <key>CFBundleDisplayName</key><string>QwenBar</string>
    <key>CFBundleIdentifier</key><string>io.github.oviron.qwen-bar</string>
    <key>CFBundleExecutable</key><string>QwenBar</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP_DIR"
echo "Built: $APP_DIR"
