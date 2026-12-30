#!/bin/sh
# Builds .build/Adjuster.app. Needs macOS 15+ on Apple silicon, the Xcode Command Line Tools and
# Blood (https://blood-lang.org). Set CODESIGN_ID to sign with your own certificate.
set -eu
cd "$(dirname "$0")/.."
command -v blood >/dev/null || { echo "blood is not on PATH; see https://blood-lang.org" >&2; exit 1; }

VERSION=$(sed -n 's/^    version: "\(.*\)"$/\1/p' package.blood)
APP=.build/Adjuster.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

export MACOSX_DEPLOYMENT_TARGET=15.0
blood build adjuster.main --opt s -o .build/adjuster
cp .build/adjuster "$APP/Contents/MacOS/Adjuster"
strip -x "$APP/Contents/MacOS/Adjuster"
cp assets/Adjuster.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.sahilfruitwala.adjuster</string>
  <key>CFBundleName</key><string>Adjuster</string>
  <key>CFBundleExecutable</key><string>Adjuster</string>
  <key>CFBundleIconFile</key><string>Adjuster</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>Adjuster</string>
    <key>CFBundleURLSchemes</key><array><string>adjuster</string></array>
  </dict></array>
</dict></plist>
PLIST

# Without a certificate the signature changes with each build, and macOS asks for access again.
codesign --force --options runtime --sign "${CODESIGN_ID:--}" "$APP"
echo "built $APP ($(du -sk "$APP" | cut -f1) KB)"
