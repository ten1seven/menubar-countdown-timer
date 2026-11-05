#!/bin/bash
# Builds the release binary, wraps it in build/MenubarTimer.app, and signs it.
#
#   ./build-app.sh             build + sign
#   ./build-app.sh --notarize  also submit to Apple's notary service and staple
#   ./build-app.sh --install   also copy to /Applications and relaunch from there
#   (flags can be combined: ./build-app.sh --notarize --install)
#
# Notarizing needs a stored notarytool credential. Create one once with:
#   xcrun notarytool store-credentials "$NOTARY_PROFILE" --apple-id you@example.com --team-id 7G49Y875S8
# (it prompts for an app-specific password from appleid.apple.com).
# Besides being required for distribution, notarization appears to be what
# macOS 26+ wants before showing the app's icon in Notification Center and
# its settings; unnotarized apps get a blank placeholder there.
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
NOTARY_PROFILE="${NOTARY_PROFILE:-MenubarTimer}"

DO_NOTARIZE=0; DO_INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --notarize) DO_NOTARIZE=1 ;;
    --install) DO_INSTALL=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

swift build -c release
BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/${APP_NAME}"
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
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
else
  echo "No Developer ID certificate found; signing ad-hoc"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict --verbose=1 "$APP"

echo "Built $APP"

if [[ "$DO_NOTARIZE" == 1 ]]; then
  if [[ -z "$IDENTITY" ]]; then
    echo "Notarization needs a Developer ID signature; none found." >&2; exit 1
  fi
  ZIP="build/${APP_NAME}.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Submitting to the notary service (profile: $NOTARY_PROFILE)…"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  spctl -a -vv "$APP"
  echo "Notarized and stapled $APP"
fi

if [[ "$DO_INSTALL" == 1 ]]; then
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
