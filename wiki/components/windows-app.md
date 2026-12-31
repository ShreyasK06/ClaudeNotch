# Windows app (`windows/`), early preview

Electron app ported from the Mac core (`windows/src/core.js` header). Not yet run on Windows (README).

## Files
- `src/main.js`: tray, island window at the top of the screen, chat window, global shortcuts Control+Alt+S (toggle input) and Control+Alt+C (chat), single-instance lock. Storage in Electron `userData`: `conversation.json`, `settings.json`.
- `src/core.js` (pure, tested): `SYSTEM_PROMPT` with the same STATUS rules, `DEFAULT_CONTROL` (Windows-MCP via `uvx windows-mcp serve`, blocks its `Shell` and `Powershell` tools), `buildArgs`, `splitStatus`, `describe`, `parseLine`, `friendlyError`, `findWingetToolDirs`.
- `src/preload.js`, `src/ui.js`, `src/island.{html,js}`, `src/chat.{html,js}`: renderer side. `assets/`: icons.
- `test/core.test.js`: 8 `node --test` tests.

## How it differs from the Mac app
- One `claude -p` process **per task** (task passed after `--`), follow-ups via `--resume`; no mid-task additions.
- Locked down: `--allowedTools=mcp__<control>__*`, `--disallowedTools` for blocked tools, `--strict-mcp-config`, `--disable-slash-commands`, `--setting-sources project`. The Mac app dropped these for autonomous mode.
- Runs in the home folder; island is unfocusable while running so it can't steal Claude's keystrokes; done auto-hides after 8 s.
- `resolveClaude()` finds `claude.exe` from the native installer or falls back to an npm install run through Electron's Node.
- Control server can be changed in `settings.json` (`control`) or `CLAUDENOTCH_CONTROL_JSON`.

## Build and release
`cd windows && npm install && npm test && npm run dist` (electron-builder NSIS). CI: `.github/workflows/windows.yml`, see [../how-to-run.md](../how-to-run.md).
