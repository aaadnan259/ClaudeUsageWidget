#!/bin/bash
# Packages build/ClaudeUsageWidget.app into
# build/ClaudeUsageWidget-v<version>-macOS-universal.dmg, with an Applications shortcut
# and a short install note. Needs no Apple Developer account and no secrets.
#
# Usage: macos/scripts/make_dmg.sh <version>
set -euo pipefail
VERSION="${1:-0.0.0}"
VERSION="${VERSION#v}"
cd "$(dirname "$0")/.."

APP="build/ClaudeUsageWidget.app"
[ -d "$APP" ] || { echo "run scripts/build_app.sh first" >&2; exit 1; }
DMG="build/ClaudeUsageWidget-v${VERSION}-macOS-universal.dmg"
STAGE="build/dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp Resources/INSTALL.txt "$STAGE/How to install.txt"
hdiutil create -volname "Claude Usage Widget" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
rm -rf "$STAGE"
# the checksum names the bare file, so `shasum -a 256 -c` works on a downloaded pair
(cd build && shasum -a 256 "$(basename "$DMG")" | tee "$(basename "$DMG").sha256")
echo "built $DMG"
