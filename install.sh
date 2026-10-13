#!/bin/bash
# Builds ~/Applications/ThemeManager.app, a launcher for the Python package.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/ThemeManager.app"
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>ThemeManager</string>
    <key>CFBundleIdentifier</key><string>com.thememanager.app</string>
    <key>CFBundleName</key><string>ThemeManager</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
cat > "$APP/Contents/MacOS/ThemeManager" <<LAUNCH
#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:\$PATH"
cd "$SRC"
exec python3 -m theme_manager
LAUNCH
chmod +x "$APP/Contents/MacOS/ThemeManager"
echo "Installed $APP"
