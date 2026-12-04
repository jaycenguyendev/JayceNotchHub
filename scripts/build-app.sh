#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
swift build -c "$CONFIG" --arch arm64
BIN_DIR="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)"

APP="build/JayceNotchHub.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/JayceNotchHub" "$APP/Contents/MacOS/JayceNotchHub"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

clang -dynamiclib -fobjc-arc -O2 -arch arm64 -framework Foundation \
    Bridge/NowPlayingBridge.m -o "$APP/Contents/Resources/libNowPlayingBridge.dylib"
cp Bridge/nowplaying.pl "$APP/Contents/Resources/nowplaying.pl"

codesign --force --sign - "$APP/Contents/Resources/libNowPlayingBridge.dylib" >/dev/null
# Pin the designated requirement to the bundle ID. A plain ad-hoc signature is
# tied to the binary's hash, so macOS would revoke Accessibility and Screen
# Recording after every rebuild.
codesign --force --sign - \
    --requirements '=designated => identifier "com.jaycenguyendev.JayceNotchHub"' \
    "$APP" >/dev/null

echo "Built $APP"
