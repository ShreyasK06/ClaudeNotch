#!/bin/bash
# Builds build/ClaudeNotch.app, signed with a stable local identity so macOS permissions survive rebuilds.
#   INSTALL=1   also copy it to ~/Applications (quits a running copy first)
#   SIGN_IDENTITY="name or hash"   use another code-signing identity instead
# Without any identity it falls back to an ad-hoc signature, and then macOS will ask for Screen Recording
# and Accessibility again after every rebuild (the script says so loudly).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ClaudeNotch"
APP="$PWD/build/ClaudeNotch.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/ClaudeNotch"
cp Resources/Info.plist "$APP/Contents/Info.plist"

IDENTITY="${SIGN_IDENTITY:-Claude Notch Local Signing}"
if ! security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
    scripts/make-signing-identity.sh || true
fi
if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
    echo "Signing with identity: $IDENTITY"
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "WARNING: no code-signing identity available; signing ad hoc." >&2
    echo "         macOS will ask you to re-grant Screen Recording and Accessibility after every rebuild." >&2
    codesign --force --sign - "$APP"
fi
codesign --verify --verbose "$APP"
echo "Designated requirement: $(codesign -d -r- "$APP" 2>&1 | grep designated | sed 's/.*=> //')"
echo "Built $APP"

if [ "${INSTALL:-0}" = "1" ]; then
    pkill -x ClaudeNotch || true; sleep 0.5
    mkdir -p "$HOME/Applications"
    # ditto overwrites in place, keeping the same bundle path (and so the same login item).
    ditto "$APP" "$HOME/Applications/ClaudeNotch.app"
    echo "Installed ~/Applications/ClaudeNotch.app"
fi
