#!/bin/bash
# Builds build/ClaudeUsageWidget.app: a universal (arm64 + x86_64) release binary with an
# Info.plist and icon.
#
# Signing: the bundle gets an ad-hoc signature ("codesign -s -"). That is NOT a Developer
# ID signature and the app is NOT notarized; it only makes the bundle internally
# consistent (Apple Silicon refuses to run code with no signature at all). Gatekeeper
# still treats the app as from an unidentified developer.
#
# Usage: macos/scripts/build_app.sh [version]     e.g. 1.0.0 (default 0.0.0)
set -euo pipefail
VERSION="${1:-0.0.0}"
VERSION="${VERSION#v}"
BUILD="${GITHUB_RUN_NUMBER:-1}"
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/ClaudeUsageWidget"

APP="build/ClaudeUsageWidget.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeUsageWidget"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

swift scripts/make_icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"
lipo -info "$APP/Contents/MacOS/ClaudeUsageWidget"
echo "built $APP ($VERSION)"
