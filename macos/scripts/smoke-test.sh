#!/bin/bash
set -euxo pipefail
APP="${1:-$(cd "$(dirname "$0")/.." && pwd)/dist/DeepX Jarvis.app}"
BIN="$APP/Contents/MacOS/DeepXMac"
test -d "$APP"
test -x "$BIN"
test -s "$APP/Contents/Resources/AppIcon.icns"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$APP/Contents/Info.plist")" = "AppIcon"
test -s "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist"
lipo "$BIN" -verify_arch x86_64
file "$BIN" | grep -q 'x86_64'
MINOS="$(otool -l "$BIN" | awk '/LC_BUILD_VERSION/{found=1;next} found && /minos/{print $2;exit}')"
echo "Minimum macOS deployment target: $MINOS"
case "$MINOS" in 12.3|12.3.0|12.4*|12.5*|12.6*|12.7*|13.*|14.*|15.*) ;; *) echo "Unexpected minimum macOS version: $MINOS" >&2; exit 1 ;; esac
WEBP_COUNT="$(find "$APP/Contents/Resources" -type f -name '*.webp' | wc -l | tr -d ' ')"
echo "Bundled original companion assets: $WEBP_COUNT"
if [ "$WEBP_COUNT" -lt 60 ]; then
  echo "Expected at least 60 original companion WebP assets, found $WEBP_COUNT" >&2
  exit 1
fi
codesign --verify --deep "$APP"
echo "PASS: Intel x86_64, Monterey-compatible app bundle, ICNS app icon, PkgInfo, signed bundle, $WEBP_COUNT original WebP assets."
