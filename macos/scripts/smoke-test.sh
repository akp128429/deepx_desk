#!/bin/bash
set -euxo pipefail
APP="${1:-$(cd "$(dirname "$0")/.." && pwd)/dist/DeepX Jarvis.app}"
APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
BIN="$APP/Contents/MacOS/DeepXMac"
test -d "$APP"
test -x "$BIN"
test -s "$APP/Contents/Resources/AppIcon.icns"
test -x "$APP/Contents/Resources/llama-server"
lipo "$APP/Contents/Resources/llama-server" -verify_arch x86_64
file "$APP/Contents/Resources/llama-server" | grep -q 'x86_64'
"$APP/Contents/Resources/llama-server" --version >/dev/null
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
test -s "$APP/Contents/Resources/aura_idle.webp"
codesign --verify --deep "$APP"
# Exercise the actual GUI launch path on the macOS CI desktop session and catch immediate crashes.
open -a "$APP"
sleep 8
if ! pgrep -x DeepXMac >/dev/null; then
  echo "DeepXMac exited during startup; launch regression detected." >&2
  exit 1
fi
pkill -x DeepXMac || true
echo "PASS: Intel x86_64, Monterey-compatible bundle, app icon, resources, signed app and GUI launch."
