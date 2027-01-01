#!/bin/bash
# Builds HoldPad, installs it in ~/Applications and opens it.
# With --package it only makes build/HoldPad.zip, for a release.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname)" != "Darwin" ]; then echo "HoldPad only builds on a Mac."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's command line tools are needed. Finish the installer that opens, then run this again."
  xcode-select --install || true
  exit 1
fi

ID="local.holdpad.app"
APP="build/HoldPad.app"
DEST="$HOME/Applications/HoldPad.app"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/"
echo "Building…"
ARCHS="$(uname -m)"
if [ "${1:-}" = "--package" ]; then ARCHS="arm64 x86_64"; fi
for arch in $ARCHS; do
  xcrun swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" Sources/*.swift -o "build/HoldPad-$arch"
done
lipo -create build/HoldPad-* -output "$APP/Contents/MacOS/HoldPad"
rm build/HoldPad-*

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>HoldPad</string>
  <key>CFBundleExecutable</key><string>HoldPad</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"

if [ "${1:-}" = "--package" ]; then
  ditto -c -k --keepParent "$APP" build/HoldPad.zip
  echo "Made build/HoldPad.zip"
  exit 0
fi

pkill -x HoldPad 2>/dev/null && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
# Each build has a new signature, so macOS must ask for Accessibility again.
tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
open "$DEST"
echo "Installed in ~/Applications. Turn on HoldPad under System Settings > Privacy & Security > Accessibility."
