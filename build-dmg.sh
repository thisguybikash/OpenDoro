#!/bin/zsh
# Build OpenDoro.app and package it as build/OpenDoro.dmg, with the usual drag-to-Applications window.
# VERSION and BUILD_NUMBER are passed through to build-app.sh.
set -euo pipefail
cd "$(dirname "$0")"

./build-app.sh

STAGE=build/dmg
DMG=build/OpenDoro.dmg
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/OpenDoro.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname OpenDoro -srcfolder "$STAGE" -format UDZO -ov "$DMG"
rm -rf "$STAGE"
echo "Built $PWD/$DMG"
