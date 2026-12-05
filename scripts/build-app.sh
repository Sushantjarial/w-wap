#!/bin/bash
# Builds w-wap.app from the Swift package. Works with just the Command Line Tools (no Xcode).
#   scripts/build-app.sh            -> build/w-wap.app
#   scripts/build-app.sh --install  -> also copies it to ~/Applications and opens it
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
APP="$ROOT/build/w-wap.app"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/WWap" "$APP/Contents/MacOS/WWap"
cp "$ROOT/Support/Info.plist" "$APP/Contents/Info.plist"

# App icon from assets/icon.svg (best effort; the app works without it).
ICON_TMP="$(mktemp -d)"
if qlmanage -t -s 1024 -o "$ICON_TMP" "$ROOT/assets/icon.svg" >/dev/null 2>&1 && [ -f "$ICON_TMP/icon.svg.png" ]; then
    SET="$ICON_TMP/AppIcon.iconset"
    mkdir -p "$SET"
    for size in 16 32 128 256 512; do
        sips -z $size $size "$ICON_TMP/icon.svg.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
        sips -z $((size * 2)) $((size * 2)) "$ICON_TMP/icon.svg.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns" || true
fi
rm -rf "$ICON_TMP"

# Ad-hoc signature so macOS can remember the Automation permission for this app.
codesign --force --deep --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    pkill -x WWap 2>/dev/null || true
    rm -rf "$HOME/Applications/w-wap.app"
    cp -R "$APP" "$HOME/Applications/w-wap.app"
    open "$HOME/Applications/w-wap.app"
    echo "Installed to ~/Applications/w-wap.app"
fi
