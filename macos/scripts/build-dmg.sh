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
# Build the CPU-only x86_64 llama.cpp server once in CI and bundle it with the app.
# The user downloads only the selected GGUF weights from inside DeepX Jarvis.
command -v cmake >/dev/null || { echo "CMake is required to build the bundled local inference runtime." >&2; exit 1; }
LLAMA_SRC="$DIST/llama.cpp"
LLAMA_BUILD="$DIST/llama-build"
rm -rf "$LLAMA_SRC" "$LLAMA_BUILD"
git clone --depth 1 https://github.com/ggml-org/llama.cpp.git "$LLAMA_SRC"
cmake -S "$LLAMA_SRC" -B "$LLAMA_BUILD" \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DLLAMA_BUILD_SERVER=ON \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_EXAMPLES=OFF \
  -DGGML_NATIVE=OFF \
  -DGGML_AVX2=ON \
  -DGGML_METAL=OFF
cmake --build "$LLAMA_BUILD" --config Release --target llama-server -j 2
LLAMA_SERVER="$(find "$LLAMA_BUILD" -type f -name llama-server -perm -111 -print -quit)"
test -n "$LLAMA_SERVER"
cp "$LLAMA_SERVER" "$APP/Contents/Resources/llama-server"
chmod 755 "$APP/Contents/Resources/llama-server"
file "$APP/Contents/Resources/llama-server"
lipo "$APP/Contents/Resources/llama-server" -verify_arch x86_64
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
RESOURCE_BUNDLE="$(find "$ROOT/.build/x86_64-apple-macosx/release" -maxdepth 3 -type d \( -name "*.bundle" -o -name "*.resources" \) -print -quit)"
if [ -n "$RESOURCE_BUNDLE" ] && [ -d "$RESOURCE_BUNDLE" ]; then
  cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/"
  COMPANION_DIR="$(find "$RESOURCE_BUNDLE" -type d -name Companions -print -quit)"
  # SwiftPM .process flattens these WebP files in some toolchain versions.
  # Copy every source image to the app resource root as a stable lookup location.
  find "$RESOURCE_BUNDLE" -type f -name '*.webp' -exec cp {} "$APP/Contents/Resources/" \;
else
  echo "SwiftPM resource bundle was not generated under .build/release." >&2
  find "$ROOT/.build/x86_64-apple-macosx/release" -maxdepth 3 -type d -print >&2
  exit 1
fi
ASSET_COUNT="$(find "$APP/Contents/Resources" -type f -name '*.webp' | wc -l | tr -d ' ')"
if [ "$ASSET_COUNT" -lt 60 ]; then
  echo "Companion resources missing from app bundle: found $ASSET_COUNT WebP files" >&2
  exit 1
fi
ICONSET="$DIST/AppIcon.iconset"
mkdir -p "$ICONSET"
swift "$ROOT/scripts/make-app-icon.swift" "$DIST/AppIcon-1024.png"
for spec in "16:icon_16x16.png" "32:icon_16x16@2x.png" "32:icon_32x32.png" "64:icon_32x32@2x.png" "128:icon_128x128.png" "256:icon_128x128@2x.png" "256:icon_256x256.png" "512:icon_256x256@2x.png" "512:icon_512x512.png" "1024:icon_512x512@2x.png"; do
  size="${spec%%:*}"; name="${spec#*:}"
  sips -z "$size" "$size" "$DIST/AppIcon-1024.png" --out "$ICONSET/$name" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
test -s "$APP/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - "$APP"
hdiutil create -volname "DeepX Jarvis" -srcfolder "$APP" -ov -format UDZO "$DMG"
hdiutil verify "$DMG"
file "$APP/Contents/MacOS/DeepXMac"
lipo "$APP/Contents/MacOS/DeepXMac" -info
test -s "$DMG"
echo "Created $DMG"
