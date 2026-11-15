#!/bin/bash
# Builds the SwiftPM executable and wraps it into GlanceSwitch.app.
#
# We hand-roll the .app bundle instead of using an .xcodeproj because this project has no
# Xcode project file (xcodegen/tuist aren't installed) — but TCC (Camera, Accessibility)
# keys its prompts off a bundled, code-signed app with an Info.plist, not a bare SwiftPM
# binary, so this wrapping step is required for the camera/Accessibility permission flows
# to work at all, not just for distribution polish.
set -euo pipefail

CONFIG="${1:-debug}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="GlanceSwitch"
APP_BUNDLE="$ROOT_DIR/build/$APP_NAME.app"

echo "==> swift build -c $CONFIG"
swift build --package-path "$ROOT_DIR" -c "$CONFIG"

BIN_PATH="$ROOT_DIR/.build/$CONFIG/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

echo "==> code signing with stable local identity"
# Ad-hoc signing (--sign -) gives every build a brand-new, unstable identity, which makes
# TCC (Camera/Accessibility) silently invalidate prior permission grants on every rebuild.
# "GlanceSwitch Local Dev" is a self-signed code-signing cert in the login keychain whose
# identity stays constant across rebuilds, so permission grants persist. See:
#   security find-identity -v -p codesigning
SIGNING_IDENTITY="GlanceSwitch Local Dev"
codesign --force --deep --sign "$SIGNING_IDENTITY" "$APP_BUNDLE"

echo "==> done: $APP_BUNDLE"
echo "    open \"$APP_BUNDLE\""
echo "    (first launch will prompt for Camera and Accessibility access)"
