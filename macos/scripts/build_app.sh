#!/bin/bash
# Builds build/Claudial.app: a universal (arm64 + x86_64) release binary with an
# Info.plist and both app icons (AppIcon.icns = Dark Glass, the Finder icon; AppIcon-Dark /
# AppIcon-Light.icns for the "App icon" setting). The SwiftPM product keeps its old name
# (`swift run ClaudeUsageWidget`); only the bundle and its executable are called Claudial.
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

APP="build/Claudial.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Claudial"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

for v in Dark Light; do
    swift scripts/make_icon.swift "$(echo "$v" | tr '[:upper:]' '[:lower:]')" "build/AppIcon-$v.iconset"
    iconutil -c icns "build/AppIcon-$v.iconset" -o "$APP/Contents/Resources/AppIcon-$v.icns"
done
cp "$APP/Contents/Resources/AppIcon-Dark.icns" "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"
lipo -info "$APP/Contents/MacOS/Claudial"
echo "built $APP ($VERSION)"
