#!/bin/bash
set -euo pipefail
APP="${1:-$(cd "$(dirname "$0")/.." && pwd)/dist/DeepX Jarvis.app}"
BIN="$APP/Contents/MacOS/DeepXMac"
test -d "$APP"
test -x "$BIN"
plutil -lint "$APP/Contents/Info.plist"
lipo "$BIN" -verify_arch x86_64
file "$BIN" | grep -q 'x86_64'
otool -l "$BIN" | grep -A5 'LC_BUILD_VERSION' | grep -q 'minos 12.3'
WEBP_COUNT="$(find "$APP/Contents/Resources" -type f -name '*.webp' | wc -l | tr -d ' ')"
if [ "$WEBP_COUNT" -lt 60 ]; then
  echo "Expected at least 60 original companion WebP assets, found $WEBP_COUNT" >&2
  exit 1
fi
codesign --verify --deep --strict "$APP"
echo "PASS: Intel x86_64, min macOS 12.3, valid bundle signature, $WEBP_COUNT original WebP assets."
