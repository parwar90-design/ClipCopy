#!/bin/bash
# Builds ClipCopy.app next to this script.
set -e
cd "$(dirname "$0")"
APP=ClipCopy.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -parse-as-library -O -target "$(uname -m)-apple-macos13.0" ClipCopy.swift -o "$APP/Contents/MacOS/ClipCopy"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>ClipCopy</string>
  <key>CFBundleIdentifier</key><string>local.clipcopy</string>
  <key>CFBundleExecutable</key><string>ClipCopy</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1.0</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
