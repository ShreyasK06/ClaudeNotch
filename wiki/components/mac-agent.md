# Mac agent (`Sources/ClaudeNotch/Agent.swift`)

`@MainActor final class Agent: ObservableObject`: one per app; owns the `claude` process and the conversation.

## State
- Published: `messages` (`ChatMessage` with role user/assistant/note, optional `outcome`), `phase` (idle, running, attention(outcome), done), `steps` (last 6 step strings), `island` mode (hidden, ready, running, attention, done), `isActive`, `draft`, `voiceNote`, `queued` (sent but not yet read by Claude).
- Private: `sessionID`, `process`, `generation` counter (output from a killed process is ignored), `pending` (task to retry after permissions), `ranDesktop`, `turnTexts`.

## Lifecycle
- `activate()` -> `turnOn(resume: false)` + `launch()`. `turnOn(resume: true)` keeps the saved thread (`claudenotch://ask?...&continue=1`).
- `send(text)`: "stop"/"close" deactivates; otherwise appends to `messages` and `queued` and writes to stdin. If there is no live process, `write` relaunches with `--resume` and re-sends everything still queued.
- `stop()`: kills the process, agent stays on; next message resumes the session.
- `deactivate()`: kills the process and hides the island. `newConversation()`: new session if not running.
- `launch()`: resolves `claude` from `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, `~/.claude/local`; DeskDive from `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`. Strips `CLAUDE_CODE_*`, `CLAUDECODE`, `CLAUDE_PID`, `CLAUDE_EFFORT` from the child env, prepends Homebrew paths to `PATH`, sets `F_SETNOSIGPIPE` on stdin, discards stderr. `Orphan.record` remembers the pid.
- `killProcess()`: terminate, then SIGKILL after 3 s if still running ("do not leave it driving the Mac").

## Results
`finish(text:outcome:)` appends the answer; when nothing is still queued it sets done (green) or attention (amber + "Glass" sound). If a DeskDive run failed with permission-like text: if macOS says both grants are on, flag `captureFailed` and suggest Repair permissions; otherwise store the turn as `pending`, open the permissions card, and auto-retry when both are granted.

## Persistence
`~/Library/Application Support/ClaudeNotch/conversation.json` stores `sessionID`, `messages`, `cwd`. On load, the session is dropped if `cwd` changed.

## Gotchas
- A resumed process that exits non-zero before its init line means the saved session is gone: start fresh once and say so (`terminated`).
- stdout lines are hopped to the main queue in order so `consumed` is seen before its `result`.
- `seedForSnapshot` exists for the `--snapshot` render mode.
