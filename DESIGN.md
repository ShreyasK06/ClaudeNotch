# Claude Hotkey: design (draft for approval, 2026-12-17)

## Intent
Press a hotkey, dictate or type a task (Wispr Flow types into the box), press Enter, and Claude Code runs it headless with DeskDive controlling the Mac. No terminal. A menu-bar icon shows what Claude is doing and lets the user stop it.

## Goals
- One hotkey opens a prompt box; Enter submits.
- Live status in the menu bar: running/idle, plus the latest step (e.g. "clicking Instagram"). Dropdown shows recent steps and the final answer.
- Stop button kills the run immediately.
- Notification when a task finishes or fails.
- DeskDive session auto-resumes if it is paused.

## Non-goals
- Controlling the Mac from outside it (phone, other networks). Separate project if wanted later.
- Chat history, multi-turn conversations, a polished native UI.

## Anti-goals (failure even if it "works")
- A misheard dictation causing damage. Claude gets only DeskDive tools (no shell, no file edits).
- Silent runs the user cannot see or stop.

## Constraints
- Needs the Mac awake and signed in. macOS Accessibility and Screen Recording permissions apply.
- DeskDive keeps its own confirmation for destructive actions; leave that on.

## Approaches considered
1. macOS Shortcut + keyboard shortcut: simplest, but no progress view or stop.
2. Shortcut + Karabiner for exact Fn+S: adds a fragile layer, same lack of tracking.
3. Menu-bar app (Swift): best UI, most work, needs Xcode.
Chosen by user: combine 1 and 3 (hotkey plus tracking and stop).

## How it's built (my calls, for the user to check)
- Tool: **Hammerspoon** (Lua). Gives a global hotkey, a menu-bar item, a text prompt and process control without Xcode. Unverified: whether it can catch Fn+S through its key-event watcher; fallback is another combo such as Ctrl+Option+S.
- Run: `claude -p "<task>" --output-format stream-json --allowedTools "mcp__deskdive__*"`; parse the stream to show each step.
- Stop: terminate that process.
- Wispr Flow needs no integration; it types into the prompt box.

## Left to the builder
Exact menu layout, notification wording, log location, how the pause-resume is handled.
