#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DIST="$ROOT/dist"
APP="$DIST/DeepX Jarvis.app"
DMG="$DIST/DeepX-Jarvis-macOS-Intel.dmg"
rm -rf "$APP" "$DMG"
mkdir -p "$DIST" "$APP/Contents/MacOS" "$APP/Contents/Resources"
export MACOSX_DEPLOYMENT_TARGET=12.3
swift build -c release --arch x86_64
BIN="$ROOT/.build/x86_64-apple-macosx/release/DeepXMac"
test -x "$BIN"
cp "$BIN" "$APP/Contents/MacOS/DeepXMac"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
RESOURCE_BUNDLE="$(find "$ROOT/.build/x86_64-apple-macosx/release" -maxdepth 3 -type d \( -name "*.bundle" -o -name "*.resources" \) -print -quit)"
if [ -n "$RESOURCE_BUNDLE" ] && [ -d "$RESOURCE_BUNDLE" ]; then
  cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/"
else
  echo "SwiftPM resource bundle was not generated under .build/release." >&2
  find "$ROOT/.build/x86_64-apple-macosx/release" -maxdepth 3 -type d -print >&2
  exit 1
fi
codesign --force --deep --sign - "$APP"
hdiutil create -volname "DeepX Jarvis" -srcfolder "$APP" -ov -format UDZO "$DMG"
hdiutil verify "$DMG"
file "$APP/Contents/MacOS/DeepXMac"
lipo -info "$APP/Contents/MacOS/DeepXMac"
test -s "$DMG"
echo "Created $DMG"
