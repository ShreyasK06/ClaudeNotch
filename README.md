# Claude Hotkey

Press **Ctrl+Option+S**, type or dictate a task (Wispr Flow works), press Run. Headless Claude Code runs it with DeskDive controlling the Mac. A small floating panel (top-right, never steals focus) narrates each step live, e.g. "Opening Google Chrome", with a **Stop** button. When the task finishes it shows the answer with **✕ Close**; **Esc** closes it too, and it hides itself after 10 seconds (it stays open while the mouse is over it). There is no menu-bar icon.

## Setup
1. `brew install --cask hammerspoon`, open it.
2. System Settings → Privacy & Security: enable Hammerspoon under **Accessibility** and **Screen & System Audio Recording** (DeskDive runs as a child of Hammerspoon, so it inherits this).
3. `~/.hammerspoon/init.lua` contains one line: `dofile(os.getenv("HOME") .. "/claude-hotkey/init.lua")`. Reload Hammerspoon.

## Change the hotkey
Edit `HOTKEY` at the top of `init.lua`, then reload.

## Safety
Claude is given only `mcp__deskdive__*` tools (no shell, no file edits). DeskDive's own destructive-action confirmation stays on.

## Tests
`lua tests/stream_test.lua && lua tests/runner_test.lua && lua tests/hudmodel_test.lua` (needs `brew install lua`).

## Verified (2026-12-17)
Stop mid-run kills the process; reloading Hammerspoon mid-run leaves no `claude` process; blank input starts nothing; live steps show in the panel; Esc and auto-hide close it; a second run is not closed by the first run's timer.
Fn+S was skipped on purpose: fn is Wispr Flow's dictation key. Not yet verified: a task that actually drives the screen (needs Screen Recording for Hammerspoon).

## Note
The small "Ready/Stopped" pill at the top-center is DeskDive's own HUD, not this app's. DeskDive only offers `--hud-top-offset` and `--hud-scale` for it in MCP mode.
