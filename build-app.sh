#!/bin/zsh
# Build OpenDoro.app (release) into ./build without Xcode — Swift command line tools are enough.
set -euo pipefail
cd "$(dirname "$0")"

# Version shown in the app; the release workflow sets VERSION from the git tag (v2.1.0 -> 2.1.0).
# Betas carry a suffix: 2.1.0-beta.1.
VERSION="${VERSION:-2.1.0-beta.1}"
BUILD_NUMBER="${BUILD_NUMBER:-2}"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/OpenDoro"

APP=build/OpenDoro.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/OpenDoro"
# SwiftPM with the command line tools records the deployment target (14.0) as the SDK the app was
# built with. macOS draws apps built with an SDK older than 26 in the old style, without Liquid
# Glass, so record the SDK it was really built with.
vtool -set-build-version macos 14.0 "$(xcrun --show-sdk-version)" -replace \
  -output "$APP/Contents/MacOS/OpenDoro" "$APP/Contents/MacOS/OpenDoro"
cp Resources/OpenDoro.sdef "$APP/Contents/Resources/OpenDoro.sdef"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # drawn by Resources/AppIcon/make-icon.swift

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>OpenDoro</string>
  <key>CFBundleDisplayName</key><string>OpenDoro</string>
  <key>CFBundleIdentifier</key><string>local.opendoro.app</string>
  <key>CFBundleExecutable</key><string>OpenDoro</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleScriptEnabled</key><true/>
  <key>OSAScriptingDefinition</key><string>OpenDoro.sdef</string>
  <key>NSAppleEventsUsageDescription</key><string>OpenDoro controls your browser's tabs to block websites during a session.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>OpenDoro adds completed sessions to the calendar you choose.</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>OpenDoro</string>
      <key>CFBundleURLSchemes</key><array><string>opendoro</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $PWD/$APP"
