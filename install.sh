#!/bin/bash
# Builds the native app and installs it into ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"
APP="$HOME/Applications/ThemeManager.app"
scripts/build_app.sh
mkdir -p "$HOME/Applications"
rm -rf "$APP"
ditto dist/ThemeManager.app "$APP"
echo "Installed $APP"
