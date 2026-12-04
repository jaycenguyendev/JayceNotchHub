#!/bin/bash
# Installs the latest JayceNotchHub release.
#   curl -fsSL https://jaycenotchhub.vercel.app/install.sh | bash
# Files fetched with curl aren't quarantined, so macOS opens the app without
# the "unidentified developer" prompt that a browser download triggers.
set -euo pipefail

APP="JayceNotchHub"
URL="https://github.com/jaycenguyendev/JayceNotchHub/releases/latest/download/JayceNotchHub.zip"
DEST="${JNH_INSTALL_DIR:-/Applications}"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "JayceNotchHub runs on macOS only." >&2
  exit 1
fi
if [ "$(uname -m)" != "arm64" ]; then
  echo "JayceNotchHub needs a Mac with Apple Silicon." >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "→ Downloading $APP…"
curl -fL --progress-bar "$URL" -o "$tmp/$APP.zip"
ditto -x -k "$tmp/$APP.zip" "$tmp"

if [ ! -w "$DEST" ]; then
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
fi

pkill -x "$APP" 2>/dev/null || true
rm -rf "$DEST/$APP.app"
mv "$tmp/$APP.app" "$DEST/"
xattr -dr com.apple.quarantine "$DEST/$APP.app" 2>/dev/null || true

echo "✓ Installed to $DEST/$APP.app"
if [ -z "${JNH_NO_OPEN:-}" ]; then
  open "$DEST/$APP.app"
  echo "  Hover the notch to get started."
fi
