#!/bin/bash
# Claude Notch installer for macOS. Run it with:
#   curl -fsSL https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main/scripts/install-mac.sh | bash
# It checks prerequisites, builds the app from source (so macOS keeps your permissions across updates),
# installs it to ~/Applications and opens it. Safe to run again to update.
set -euo pipefail

REPO="https://github.com/ShreyasK06/ClaudeNotch.git"
SRC="${CLAUDENOTCH_SRC:-$HOME/.claude-notch/src}"
bold() { printf '\033[1m%s\033[0m\n' "$*"; }
die()  { printf '\nError: %s\n' "$*" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || die "this installer is for macOS. On Windows use the PowerShell command in the README."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || die "Claude Notch needs macOS 14 or newer."

bold "1/5 Checking prerequisites"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v claude >/dev/null || die "Claude Code was not found. Install it from https://claude.com/claude-code, sign in once, then run this again."
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install || true
  die "Installing the Xcode Command Line Tools first. When that finishes, run this command again."
fi
command -v git >/dev/null && command -v swift >/dev/null || die "git and swift are required (they come with the Xcode Command Line Tools)."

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

bold "3/5 Getting the code"
if [ -d "$SRC/.git" ]; then git -C "$SRC" pull --ff-only -q
else mkdir -p "$(dirname "$SRC")"; git clone -q "$REPO" "$SRC"; fi

bold "4/5 Building and installing (about a minute the first time)"
pkill -x ClaudeNotch 2>/dev/null || true
( cd "$SRC" && INSTALL=1 scripts/build-app.sh ) | tail -3

bold "5/5 Opening Claude Notch"
open "$HOME/Applications/ClaudeNotch.app"
cat <<'MSG'

Done. Claude Notch is in ~/Applications and in your menu bar.
First run: click "Allow…" on both rows of the checklist and switch on Claude Notch in the System Settings pane that opens.
Then press Ctrl+Option+S and ask Claude to do something.
MSG
