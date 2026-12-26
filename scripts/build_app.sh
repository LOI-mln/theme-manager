#!/bin/bash
# Builds dist/ThemeManager.app (and a zip) from the Swift package.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(sed -n 's/.*themeManagerVersion = "\(.*\)"/\1/p' Sources/ThemeManagerCore/Version.swift)"
APP="dist/ThemeManager.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ThemeManager"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ThemeManager"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>ThemeManager</string>
    <key>CFBundleIdentifier</key><string>com.thememanager.app</string>
    <key>CFBundleName</key><string>ThemeManager</string>
    <key>CFBundleDisplayName</key><string>Theme Manager</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" dist/ThemeManager-macos-arm64.zip
echo "Built $APP"
