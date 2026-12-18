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

## When Claude needs you (follow-up)
Claude must start its final message with `STATUS: DONE`, `STATUS: NEEDS_INPUT` or `STATUS: INCOMPLETE`. Only DONE auto-hides. Otherwise the panel turns amber ("needs your input" / "did NOT finish"), stays up until you close it, shows Claude's question, and a sticky notification with a sound fires. Click **Reply** or press **Ctrl+Option+R** to answer; it continues the same Claude session (`claude --resume`). A missing marker, a turn-limit stop, an error, or an exit with no answer all count as not finished, never as done. Ctrl+Option+R still works after you close the panel, until the next run starts.

## Logs
Every run is saved to `~/.claude-hotkey/logs/` (last 20 kept; stored only on your Mac, never in this repo). Click **Details** on the panel or press **Ctrl+Option+L** to open a large window with the run's steps, answer and technical details; it follows a running task live and lets you pick past runs. Raw events are capped at 4000 characters each so screenshots never fill the logs.

## Verified (2026-12-17)
Stop mid-run kills the process; reloading Hammerspoon mid-run leaves no `claude` process; blank input starts nothing; live steps show in the panel; Esc and auto-hide close it; a second run is not closed by the first run's timer.
Fn+S was skipped on purpose: fn is Wispr Flow's dictation key. Not yet verified: a task that actually drives the screen (needs Screen Recording for Hammerspoon).

## DeskDive's own pill
The small "Ready/Stopped" pill at the top-center is DeskDive's own HUD, not this app's. It can be hidden by adding `--headless` to DeskDive's MCP entry (`deskdive mcp --headless`), or moved/resized with `--hud-top-offset` and `--hud-scale`. DeskDive is a command-line tool, not an app; its settings are those arguments, a `--config` TOML file and API keys in `~/.config/deskdive/env`.
