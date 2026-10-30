#!/bin/bash
# Builds the release binary and wraps it in a .app bundle at build/MenubarTimer.app.
# A real bundle (with a bundle identifier) is required for user notifications
# and Launch at Login to work.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MenubarTimer"
APP="build/${APP_NAME}.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null

echo "Built $APP"
echo "Run it with: open $APP"
