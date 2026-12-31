# ClaudeNotchCore (`Sources/ClaudeNotchCore/Core.swift`)

Pure Foundation code with no UI, so it can be unit-tested. Tests: `Tests/ClaudeNotchCoreTests/CoreTests.swift` (swift-testing, 32 `@Test`s).

## `Outcome` and `StreamEvent`
- `Outcome`: `done`, `needsInput` (`needs_input`), `incomplete`. Anything but `done` needs the user.
- `StreamEvent`: `started(sessionID)`, `consumed(text)`, `step(String)`, `result(text, outcome, sessionID)`, `error(text, sessionID)`.

## `StreamParser`
- `parse(line)`: one line of `claude -p --output-format stream-json`. `system/init` -> `started`; replayed `user` lines (`isReplay`) -> `consumed`; `result` -> `result` or `error` (`is_error`); a non-`success` subtype forces `incomplete`; first describable `tool_use` in an `assistant` line -> `step`.
- `splitStatus(text)`: strips the leading `STATUS: X` line. Missing or unknown marker -> `incomplete`, never done.
- `describe(tool:input:)`: plain-words step text, e.g. DeskDive `desktop_observe` -> "Looking at the screen", `desktop_act` intents/actions -> "Opening X", "Clicking", "Typing"; `Agent`/`Task` -> "Delegating: ..."; `TodoWrite`/`TaskCreate`/`TaskUpdate` -> "Planning"; `Bash` -> "Running a command"; edits -> "Editing <file>". Other tools return nil (not shown).
- `usesDesktop(line:)`: did this line call an `mcp__deskdive__*` tool (only then can a screen permission explain a failure).

## `ClaudeCommand`
- `systemPrompt`: appended with `--append-system-prompt`. Key rules: never click the app's own orb/box, treat mid-task messages as additions, plan and delegate to subagents, never ask permission, new projects in `~/Projects/<short-name>`, test before reporting done, and the STATUS line rules.
- `arguments(sessionID:deskdivePath:holdFile:)`: `-p --input-format stream-json --output-format stream-json --verbose --replay-user-messages --dangerously-skip-permissions --append-system-prompt ...`, plus `--mcp-config` adding DeskDive (`mcp --headless`) if found, `--settings` with the hold hook, `--resume <id>` if a session exists.
- `workingDirectory(home:)`: `~/Projects`, created if missing, else `~`.
- `sessionStillValid(savedCwd:currentCwd:)`: Claude Code keeps sessions per working directory, so a saved session only resumes from the same one.
- `consumedCount(replay:queued:)`: how many queued messages one replay covers (the CLI joins messages that arrive together with newlines).
- `userMessage(text)`: one stdin JSON line.
- `isCloseCommand(text)`: the whole message is "stop" or "close" (ignoring case, spaces, `.` and `!`).
- `holdSettings(holdFile:)`: settings JSON with a PreToolUse hook on `mcp__deskdive__.*` that polls the hold file every 0.2 s, gives up after 500 polls (100 s) with exit 2, inside a 150 s hook timeout.

## `PermissionHints`
`looksLikePermissionError(text)`: matches screen-capture / accessibility failure wording (needs both a signal word and a topic word).
