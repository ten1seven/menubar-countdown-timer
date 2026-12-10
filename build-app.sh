#!/bin/bash
# Builds the release binary, wraps it in build/MenubarTimer.app, and signs it.
#
#   ./build-app.sh            build + sign
#   ./build-app.sh --install  also copy to /Applications and relaunch from there
#
# Releases go through scripts/release.sh, which runs this and then notarizes.
#
# Signing identity: uses $CODESIGN_IDENTITY if set, otherwise the first
# "Developer ID Application" certificate in the keychain, otherwise ad-hoc.
# A real bundle (with a bundle identifier) is required for Launch at Login
# to work.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MenubarTimer"
APP="build/${APP_NAME}.app"
INSTALL_DIR="/Applications"

# Universal, so it runs on Intel Macs too.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN_DIR="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/${APP_NAME}" "$APP/Contents/MacOS/${APP_NAME}"
# Sparkle (auto-updates). ditto keeps the framework's symlinks intact.
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Also compile the icon into an asset catalog (Assets.car + CFBundleIconName).
# Recent macOS takes the icon for notifications from the catalog and shows a
# blank placeholder for apps that only ship a legacy .icns.
CATALOG_TMP="$(mktemp -d)"
ICONSET_DIR="$CATALOG_TMP/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$ICONSET_DIR"
iconutil -c iconset Resources/AppIcon.icns -o "$CATALOG_TMP/AppIcon.iconset"
cp "$CATALOG_TMP/AppIcon.iconset"/*.png "$ICONSET_DIR/"
cp Resources/AppIcon/Contents.json "$ICONSET_DIR/Contents.json"
xcrun actool "$CATALOG_TMP/Assets.xcassets" \
  --compile "$APP/Contents/Resources" \
  --platform macosx --minimum-deployment-target 14.0 \
  --app-icon AppIcon \
  --output-partial-info-plist "$CATALOG_TMP/partial.plist" >/dev/null
rm -rf "$CATALOG_TMP"
# actool writes a trimmed .icns alongside the catalog; keep the full one.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -o '"Developer ID Application: [^"]*"' | head -1 | tr -d '"' || true)"
fi

if [[ -n "$IDENTITY" ]]; then
  echo "Signing with: $IDENTITY"
  # Inside-out, as Sparkle's docs describe for apps outside the sandbox: its helpers, the framework,
  # then the app. Hardened runtime and a secure timestamp are required for notarization.
  SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  SIGN=(codesign --force --options runtime --timestamp --sign "$IDENTITY")
  "${SIGN[@]}" "$SPARKLE/XPCServices/Installer.xpc"
  "${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
  "${SIGN[@]}" "$SPARKLE/Autoupdate"
  "${SIGN[@]}" "$SPARKLE/Updater.app"
  "${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
  "${SIGN[@]}" "$APP"
  echo "Signed with Developer ID"
else
  echo "No Developer ID certificate found; signing ad-hoc"
  codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=1 "$APP"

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
