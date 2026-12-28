# Live Session Implementation Plan

**Goal:** Claude Notch is one live agent from shortcut on to shortcut off, typed or dictated to at any time.
**Architecture:** One `claude -p` process per session, stream-json in and out. A PreToolUse hook holds DeskDive while our windows have the keyboard.
**Spec:** `docs/superpowers/specs/2026-12-28-live-session-design.md`
**Execution:** Ruflo hierarchical pattern. Coordinator (main session), `core` and `app` builders on disjoint files, then `reviewer`.

## Global constraints
- macOS 14+, Swift Package Manager, no new dependencies. Tests run with `scripts/test.sh`.
- Do not touch `windows/`. Do not install the app or run `claude` from tests. No commits.

## Verified behaviour (CLI 2.1.358)
- `--replay-user-messages` emits `{"type":"user","isReplay":true,"message":{"content":"<text>"}}` when a message is consumed.
- A message sent during a tool call joins the current turn; one sent later gets its own `result`.
- A PreToolUse command hook that waits on a file delays the tool call.

## Review focus
1. Focus stays in the island after sending, so the agent is held forever: submit must hand focus back.
2. Hold file left by a crash: removed at launch and quit; the hook gives up after 100 s with exit 2.
3. Dictated close word arrives as "Stop." and must still close.
4. Stop before the first `result`: the next message must still resume (take `session_id` from the init event).
5. Process already dead when writing: no SIGPIPE crash; respawn with `--resume`.

## Task 1 (core): `Sources/ClaudeNotchCore/Core.swift`, `Tests/ClaudeNotchCoreTests/CoreTests.swift`
Test first. Produces:
- `StreamEvent.started(sessionID: String)` from `{"type":"system","subtype":"init","session_id":…}`.
- `StreamEvent.consumed(text: String)` from a `user` line with `isReplay == true`; content is a string or `[{"type":"text","text":…}]`. Non-replay user lines (tool results) give nil.
- `ClaudeCommand.arguments(sessionID: String?, deskdivePath: String?, holdFile: String?) -> [String]` (replaces the `task:` form): `-p --input-format stream-json --output-format stream-json --verbose --replay-user-messages --dangerously-skip-permissions --append-system-prompt <systemPrompt>`; with deskdive, `--mcp-config <json>` (server `deskdive`, args `mcp --headless`); with holdFile, `--settings <holdSettings>`; with a non-empty sessionID, `--resume <id>`. Never `--strict-mcp-config`, `--disable-slash-commands`, `--setting-sources`, `--`.
- `ClaudeCommand.userMessage(_ text: String) -> Data`: one JSON line `{"type":"user","message":{"role":"user","content":text}}` ending in `\n`.
- `ClaudeCommand.isCloseCommand(_ text: String) -> Bool`: whole message is `stop` or `close`, ignoring case, surrounding space and trailing `.!`. "stop the music" is false.
- `ClaudeCommand.holdSettings(holdFile: String) -> String`: settings JSON, `hooks.PreToolUse`, matcher `mcp__deskdive__.*`, `timeout` 150, shell command polling every 0.2 s while the file exists, at most 500 polls, then stderr message "The user is typing. Try again shortly." and exit 2; else exit 0. Path single-quoted safely (contains spaces, may contain `'`). Test by running the command with `/bin/sh`.
- `systemPrompt` gains: messages can arrive while you work; treat them as additions or corrections; every final answer still begins with the STATUS line.

## Task 2 (app): `Sources/ClaudeNotch/*.swift`, `README.md`
Consumes Task 1.
- `Agent`: `isActive`, `@Published var draft`, `activate()` (fresh session, spawns process), `deactivate()` (kills it, island hidden), `send(_ text: String)` (close word deactivates; activates if off; appends message; writes to stdin; allowed while running), `stop()` (kills process, stays on, next send resumes), `newConversation()`. Running until every sent text is `consumed` and a `result` follows; an earlier `result` is appended as an answer and work continues. Unexpected exit: say so, stay on. Permission-retry logic kept.
- Island: modes `hidden, ready, running, attention, done`; every visible mode has the input. Running also shows step and Stop. No auto-hide. ✕ deactivates. Esc only returns focus to the previous app. Focus is taken on activate, click or dictation, never when a task finishes. Submitting returns focus.
- Hold: file `~/Library/Application Support/ClaudeNotch/hold` exists exactly while one of our windows is key.
- Hotkeys: ⌃⌥S on/off, ⌃⌥C chat, ⌃⌥V (key code 9) dictate toggle.
- Dictation (`Dictation.swift`): start = activate if off, focus input, open `wispr-flow://start-hands-free` without activating Wispr. Stop = open `wispr-flow://stop-hands-free`, wait up to 8 s until `draft` is non-empty and unchanged for 1 s, send. Show "Listening…" meanwhile; say so if nothing arrives or Wispr Flow is not installed.
- Chat composer can send while running (Stop button stays beside it).
- `claudenotch://ask` and `--snapshot` keep working. README describes the new behaviour.
- Verify: `swift build`, `scripts/test.sh`, snapshots of each mode.

## Task 3 (reviewer)
Review the diff against the spec and Review focus. Report only; change nothing.

## Task 4 (coordinator)
Build, install, live check per the spec's "Done when"; microphone test with the user.
