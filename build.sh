#!/bin/sh
# Builds AutoKey.app from AutoKey.swift.   Usage: sh build.sh
set -e
cd "$(dirname "$0")" || exit 1

xcode-select -p >/dev/null 2>&1 || { echo "First run: xcode-select --install   (then run this again)"; exit 1; }

mkdir -p AutoKey.app/Contents/MacOS
swiftc -O -parse-as-library AutoKey.swift -o AutoKey.app/Contents/MacOS/AutoKey

cat > AutoKey.app/Contents/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>AutoKey</string>
  <key>CFBundleIdentifier</key><string>com.bluepaper1122.autokey</string>
  <key>CFBundleExecutable</key><string>AutoKey</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF

codesign --force --sign - AutoKey.app

# A rebuilt app no longer matches its old Accessibility entry (it stays switched on but stops working),
# so clear it. macOS asks again the next time AutoKey opens.
tccutil reset Accessibility com.bluepaper1122.autokey >/dev/null 2>&1 || true

echo "Built AutoKey.app — open it and turn it on when macOS asks for Accessibility access."
