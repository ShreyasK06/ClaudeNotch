# Decisions

- **Drive the `claude` CLI headless instead of the API or Agent SDK**, so it runs on the user's Claude Code login with no key or extra bill (`README.md`). The live-session spec also rejected an Agent SDK helper because it adds a second runtime and the SDK terms restrict claude.ai login in third-party products (`docs/superpowers/specs/2026-12-28-live-session-design.md`).
- **One long-lived `claude -p` per session with stream-json input** (approach A in the live-session spec): least new code, keeps the UI, lets messages arrive mid-task; checked on CLI 2.1.358 that a mid-tool-call message folds into the same turn. Only the first message pays startup cost (README "Speed").
- **Strict STATUS contract:** only `STATUS: DONE` counts; missing marker, errors, turn/budget limits or exit without an answer are "not finished" (`Core.swift` `splitStatus`/`parse`, README).
- **Autonomous mode:** `--dangerously-skip-permissions` and the user's full setup loaded; dropped `--strict-mcp-config`, `--disable-slash-commands` and `--setting-sources project` because they also restricted other tools and subagents. Accepted by the user per the spec (`docs/superpowers/specs/2026-12-22-autonomous-mode-design.md`).
- **Work in `~/Projects`, new projects in `~/Projects/<short-name>`** rather than loose in `~` (autonomous-mode spec, `ClaudeCommand.workingDirectory`).
- **Keyboard hold via a file + PreToolUse hook** so DeskDive actions wait while the user types in the app, without blocking code/file work (`ClaudeCommand.holdSettings`, `Focus.swift`, README "Sharing the keyboard").
- **Stable local signing identity** because macOS ties Screen Recording/Accessibility grants to the code signature; ad-hoc signing would re-prompt on every rebuild (`scripts/make-signing-identity.sh`).
- **Prebuilt Mac app, signed on the user's Mac**: avoids needing Xcode tools to install, while the local certificate keeps macOS permissions across updates (`scripts/install-mac.sh`). Replaced building from source.
- **Carbon hotkeys** because they need no Accessibility permission (`HotKey.swift`).
- **Strip `CLAUDE_CODE_*` env vars** so launching from inside another Claude Code session doesn't change the child's behaviour (`Agent.launch`, README).
- **Windows build is locked down** to the control server's tools with Shell/Powershell blocked, "so Claude can only see and click" (`windows/src/core.js`). Inferred: the Mac's autonomous-mode change was scoped to Mac only (live-session spec non-goals list "The Windows app").
- **Wispr Flow through undocumented links** rather than built-in speech, accepted as fragile (README, `Dictation.swift`).
