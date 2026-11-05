#!/bin/bash
# Builds the release binary, wraps it in build/MenubarTimer.app, and signs it.
#
#   ./build-app.sh            build + sign
#   ./build-app.sh --install  also copy to /Applications and relaunch from there
#
# Signing identity: uses $CODESIGN_IDENTITY if set, otherwise the first
# "Developer ID Application" certificate in the keychain, otherwise ad-hoc.
# A real bundle (with a bundle identifier) is required for user notifications
# and Launch at Login to work.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MenubarTimer"
APP="build/${APP_NAME}.app"
INSTALL_DIR="/Applications"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -o '"Developer ID Application: [^"]*"' | head -1 | tr -d '"' || true)"
fi

if [[ -n "$IDENTITY" ]]; then
  echo "Signing with: $IDENTITY"
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
  echo "No Developer ID certificate found; signing ad-hoc"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict --verbose=1 "$APP"

echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$APP_NAME" || true
  rm -rf "$INSTALL_DIR/${APP_NAME}.app"
  ditto "$APP" "$INSTALL_DIR/${APP_NAME}.app"
  # Keep Launch Services pointing only at the installed copy. A second
  # registration for build/ can make the system attribute notifications
  # (and their icon) to the wrong bundle.
  LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$LSREGISTER" -u "$PWD/$APP" >/dev/null 2>&1 || true
  "$LSREGISTER" -f "$INSTALL_DIR/${APP_NAME}.app" >/dev/null 2>&1 || true
  echo "Installed to $INSTALL_DIR/${APP_NAME}.app"
  # The old process can still be exiting; retry briefly if the relaunch races it.
  for _ in 1 2 3 4 5; do
    open "$INSTALL_DIR/${APP_NAME}.app" 2>/dev/null && break
    sleep 1
  done
else
  echo "Run it with: open $APP"
  echo "Install it with: ./build-app.sh --install"
fi
