# Architecture

## Pieces (Mac)
```
You ─▶ Island / Chat (SwiftUI) ─▶ Agent ─▶ claude -p (one process per session) ─▶ DeskDive MCP ─▶ screen, mouse, keyboard
          ▲                         │  stdin: stream-json user messages
          └──── state, steps ◀──────┘  stdout: stream-json events, parsed by ClaudeNotchCore.StreamParser
```
- `Sources/ClaudeNotch/main.swift`: `AppDelegate` wires the agent, island, chat window, dictation, hotkeys, menu-bar item and the `claudenotch://` URL handler; also handles `--permissions`, `--login` and `--snapshot` CLI modes.
- `Sources/ClaudeNotch/Agent.swift`: owns the `claude` process and conversation state.
- `Sources/ClaudeNotchCore/Core.swift`: pure, tested logic used by the agent.

## Message flow
1. Ctrl+Option+S turns the agent on: new session, `Agent.launch()` starts `claude` with `ClaudeCommand.arguments(...)` in `~/Projects`.
2. Each message is written to stdin as one stream-json line (`ClaudeCommand.userMessage`). Messages sent while Claude is working are queued and folded into the running turn.
3. stdout lines become `StreamEvent`s: `started` (session id), `consumed` (a queued message was read, via `--replay-user-messages`), `step` (plain-words tool description for the card), `result`, `error`.
4. The final text must start with `STATUS: DONE | NEEDS_INPUT | INCOMPLETE` (`StreamParser.splitStatus`). Missing/unknown marker, error, non-success subtype, or the process exiting all mean not finished.
5. The orb shows ready / working / listening / attention (amber + sound) / done (green); the chat window shows the full thread.

## Keyboard sharing
While one of the app's windows is key, `Hold` creates a hold file (`~/Library/Application Support/ClaudeNotch/hold`). A PreToolUse hook passed with `--settings` makes every `mcp__deskdive__*` call wait while the file exists, up to 100 s, then refuses with "The user is typing" (`ClaudeCommand.holdSettings`, `Sources/ClaudeNotch/Focus.swift`). Non-screen work keeps going.

## Recovery
- Process dies: next message relaunches with `--resume <session>`; if a resumed process exits non-zero before its init line, the agent starts a fresh session once and re-sends the queue (`Agent.terminated`).
- Screen permission failure on a DeskDive run: opens the permissions card and re-sends the task once both grants are on (`Agent.finish`, `PermissionModel.onAllGranted`).

## Windows
Different model: one `claude -p` process per task with the task as an argument and `--resume` for follow-ups (`windows/src/main.js`, `windows/src/core.js`). See [components/windows-app.md](components/windows-app.md).
