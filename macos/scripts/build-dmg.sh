#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DIST="$ROOT/dist"
APP="$DIST/DeepX Jarvis.app"
DMG="$DIST/DeepX-Jarvis-macOS-Intel.dmg"
rm -rf "$APP" "$DMG"
mkdir -p "$DIST" "$APP/Contents/MacOS"
swift build -c release --arch x86_64
BIN="$ROOT/.build/x86_64-apple-macosx/release/DeepXMac"
test -x "$BIN"
cp "$BIN" "$APP/Contents/MacOS/DeepXMac"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
hdiutil create -volname "DeepX Jarvis" -srcfolder "$APP" -ov -format UDZO "$DMG"
echo "Created $DMG"
