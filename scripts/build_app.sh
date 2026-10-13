#!/bin/bash
# Builds a standalone dist/ThemeManager.app (and a zip) with PyInstaller.
set -euo pipefail
cd "$(dirname "$0")/.."
pip3 install -q pyinstaller
printf 'from theme_manager.server import main\n\nmain()\n' > build_entry.py
pyinstaller --noconfirm --windowed --name ThemeManager --osx-bundle-identifier com.thememanager.app \
  --add-data "theme_manager/templates:theme_manager/templates" \
  --add-data "theme_manager/static:theme_manager/static" \
  --add-data "scripts:scripts" -p . build_entry.py
rm -f build_entry.py
ditto -c -k --keepParent dist/ThemeManager.app dist/ThemeManager-macos-arm64.zip
echo "Built dist/ThemeManager.app"
