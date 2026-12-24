#!/bin/sh
# Builds a release binary and wraps it in MacTrackPad.app (needed for launch at login and stable permissions).
set -e
cd "$(dirname "$0")/.."
swift build -c release
APP=build/MacTrackPad.app
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/MacTrackPad" "$APP/Contents/MacOS/"
swift scripts/make-icon.swift "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.example.mactrackpad</string>
  <key>CFBundleName</key><string>MacTrackPad</string>
  <key>CFBundleExecutable</key><string>MacTrackPad</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Runs the AppleScripts you assign to trackpad corners.</string>
</dict></plist>
EOF
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"
