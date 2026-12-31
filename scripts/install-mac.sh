#!/bin/bash
# Claude Notch installer for macOS. Run it with:
#   curl -fsSL https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main/scripts/install-mac.sh | bash
# It downloads the prebuilt app (no Xcode needed), signs it with a local certificate,
# installs it to ~/Applications and opens it. Safe to run again to update.
set -euo pipefail

BASE="https://github.com/ShreyasK06/ClaudeNotch"
RAW="https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main"
bold() { printf '\033[1m%s\033[0m\n' "$*"; }
die()  { printf '\nError: %s\n' "$*" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || die "this installer is for macOS. On Windows use the PowerShell command in the README."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "Claude Notch needs macOS 14 or newer."

bold "1/5 Checking prerequisites"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v claude >/dev/null || die "Claude Code was not found. Install it from https://claude.com/claude-code, sign in once, then run this again."

bold "2/5 Checking DeskDive (lets Claude see and control your Mac)"
if [ ! -x "$HOME/.local/bin/deskdive" ]; then
  echo "DeskDive is not installed."
  if [ -r /dev/tty ]; then
    printf "Install it now with its official installer? [y/N] "; read -r answer </dev/tty || answer=n
  else answer=n; fi
  case "$answer" in
    [yY]*) curl -fsSL https://raw.githubusercontent.com/lymvista/DeskDive/main/scripts/install.sh | sh ;;
    *) die "Install DeskDive first (curl -fsSL https://raw.githubusercontent.com/lymvista/DeskDive/main/scripts/install.sh | sh), then run this again." ;;
  esac
fi

bold "3/5 Downloading the app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/app.zip" "$BASE/releases/download/mac-latest/ClaudeNotch-mac.zip" || die "could not download the app."
curl -fsSL -o "$TMP/sign.sh" "$RAW/scripts/make-signing-identity.sh" || die "could not download the signing script."
ditto -x -k "$TMP/app.zip" "$TMP"

bold "4/5 Installing"
# Sign with a certificate that stays on this Mac, so permissions survive updates.
bash "$TMP/sign.sh" || true
if ! codesign --force --sign "Claude Notch Local Signing" "$TMP/ClaudeNotch.app" 2>/dev/null; then
  echo "Could not use a local certificate. macOS will ask for permissions again after updates."
  codesign --force --sign - "$TMP/ClaudeNotch.app"
fi
pkill -x ClaudeNotch 2>/dev/null || true
sleep 0.5
mkdir -p "$HOME/Applications"
ditto "$TMP/ClaudeNotch.app" "$HOME/Applications/ClaudeNotch.app"

bold "5/5 Opening Claude Notch"
open "$HOME/Applications/ClaudeNotch.app"
cat <<'MSG'

Done. Claude Notch is in ~/Applications and in your menu bar.
First run: click "Allow…" on both rows of the checklist and switch on Claude Notch in the System Settings pane that opens.
Then press Ctrl+Option+S and ask Claude to do something.
MSG
