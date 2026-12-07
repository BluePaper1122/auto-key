#!/bin/sh
# Builds AutoKey.app from AutoKey.swift: one app for Apple Silicon and Intel Macs, macOS 12 or newer.
# Usage: sh build.sh
set -e
cd "$(dirname "$0")" || exit 1

xcode-select -p >/dev/null 2>&1 || { echo "First run: xcode-select --install   (then run this again)"; exit 1; }

# Build for both kinds of Mac, then join them into one "universal" app.
mkdir -p .build AutoKey.app/Contents/MacOS
for arch in arm64 x86_64; do
    swiftc -O -parse-as-library -target "$arch-apple-macos12.0" AutoKey.swift -o ".build/AutoKey-$arch"
done
lipo -create .build/AutoKey-arm64 .build/AutoKey-x86_64 -output AutoKey.app/Contents/MacOS/AutoKey

cat > AutoKey.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>AutoKey</string>
  <key>CFBundleIdentifier</key><string>com.bluepaper1122.autokey</string>
  <key>CFBundleExecutable</key><string>AutoKey</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - AutoKey.app

# A rebuilt app no longer matches its old Accessibility entry (it stays switched on but stops working),
# so clear it. macOS asks again the next time AutoKey opens.
tccutil reset Accessibility com.bluepaper1122.autokey >/dev/null 2>&1 || true

echo "Built AutoKey.app — open it and turn it on when macOS asks for Accessibility access."
