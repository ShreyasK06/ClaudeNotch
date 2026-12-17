# Claude Hotkey

Press **Ctrl+Option+S**, type or dictate a task (Wispr Flow works), press Run. Headless Claude Code runs it with DeskDive controlling the Mac. The menu-bar icon (◦ idle, ● running) lists live steps, the final answer, and **Stop**.

## Setup
1. `brew install --cask hammerspoon`, open it.
2. System Settings → Privacy & Security: enable Hammerspoon under **Accessibility** and **Screen & System Audio Recording** (DeskDive runs as a child of Hammerspoon, so it inherits this).
3. `~/.hammerspoon/init.lua` contains one line: `dofile(os.getenv("HOME") .. "/claude-hotkey/init.lua")`. Reload Hammerspoon.

## Change the hotkey
Edit `HOTKEY` at the top of `init.lua`, then reload.

## Safety
Claude is given only `mcp__deskdive__*` tools (no shell, no file edits). DeskDive's own destructive-action confirmation stays on.

## Tests
`lua tests/stream_test.lua && lua tests/runner_test.lua` (needs `brew install lua`).

## Verified (2026-12-17)
Stop mid-run kills the process; reloading Hammerspoon mid-run leaves no `claude` process; blank input starts nothing; live DeskDive steps show in the menu.
Fn+S was skipped on purpose: fn is Wispr Flow's dictation key. Not yet verified: a task that actually drives the screen (needs Screen Recording for Hammerspoon).
