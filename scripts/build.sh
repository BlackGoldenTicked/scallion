#!/usr/bin/env bash
# Build Scallion.app from the SwiftPM executable.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${CONFIG:-release}"
APP="Scallion.app"
BUILD_DIR=".build"

echo "▸ swift build ($CONFIG, arch native)"
swift build -c "$CONFIG"

BIN_PATH=$(swift build -c "$CONFIG" --show-bin-path)
EXE="$BIN_PATH/Scallion"

if [[ ! -f "$EXE" ]]; then
    echo "✗ Executable not found at $EXE"
    exit 1
fi

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp "$EXE" "$APP/Contents/MacOS/Scallion"
cp "bundle/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "bundle/AppIcon.icns" ]]; then
    cp "bundle/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Ad-hoc sign so TCC (Accessibility) prompts work consistently.
echo "▸ Codesign (ad-hoc)"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "✓ Done: $ROOT/$APP"
echo "  Run with:  open '$ROOT/$APP'"
echo "  Or test :  '$ROOT/$APP/Contents/MacOS/Scallion'"
