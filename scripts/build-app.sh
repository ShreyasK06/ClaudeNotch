#!/bin/bash
# Builds build/ClaudeNotch.app (ad-hoc signed). INSTALL=1 also copies it to ~/Applications.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
swift build -c release
BIN="$(swift build -c release --show-bin-path)/ClaudeNotch"
APP="$PWD/build/ClaudeNotch.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/ClaudeNotch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"
echo "Built $APP"
if [ "${INSTALL:-0}" = "1" ]; then
  pkill -x ClaudeNotch || true; sleep 0.5
  mkdir -p "$HOME/Applications"; cp -R "$APP/." "$HOME/Applications/ClaudeNotch.app/" 2>/dev/null || { mkdir -p "$HOME/Applications/ClaudeNotch.app"; cp -R "$APP/." "$HOME/Applications/ClaudeNotch.app/"; }
  echo "Installed ~/Applications/ClaudeNotch.app"
fi
