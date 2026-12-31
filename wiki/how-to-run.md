# How to run

Prerequisites (README): macOS 14+, Claude Code installed and signed in (`claude` on PATH), Xcode Command Line Tools (Swift), DeskDive added to Claude Code as MCP server `deskdive` (only needed for screen tasks). Optional: Wispr Flow.

## Mac: develop
```sh
scripts/test.sh                 # swift test with the CLT Testing framework paths (plain `swift test` can't find Testing with only the CLT)
scripts/build-app.sh            # swift build -c release -> build/ClaudeNotch.app, codesigned
INSTALL=1 scripts/build-app.sh  # also quit a running copy and ditto it into ~/Applications
.build/debug/ClaudeNotch --snapshot running out.png   # render a state offscreen
```
- Signing: `build-app.sh` uses identity "Claude Notch Local Signing" (or `SIGN_IDENTITY`), creating it with `scripts/make-signing-identity.sh` in the login keychain if missing; falls back to ad-hoc with a warning (then permissions are asked again on every rebuild). `CLAUDENOTCH_SIGN_NAME` overrides the name in the helper.

## Mac: install for users
- `scripts/install-mac.sh` (README gives the curl | bash one-liner). Downloads the prebuilt app from the `mac-latest` release and signs it locally; no Xcode tools needed for the app.
- Manual: DeskDive install + `claude mcp add --scope user deskdive -- ~/.local/bin/deskdive mcp --headless`, then clone and `INSTALL=1 scripts/build-app.sh` (README).

## App CLI (run the binary inside the installed `.app`)
- `ClaudeNotch --login on|off|status`
- `open -n ~/Applications/ClaudeNotch.app --args --permissions /tmp/p.json` writes the permission state as JSON.
- URL scheme: `claudenotch://ask?text=...` (`&continue=1` to resume), `claudenotch://chat`.

## Windows
```sh
cd windows
npm install
npm start        # electron .
npm test         # node --test "test/*.test.js"
npm run dist     # electron-builder --win nsis -> windows/dist/*.exe
```
Users run `scripts/install-windows.ps1`, which needs `uv` (offers `winget install --source winget --id astral-sh.uv`) and downloads the newest non-draft `win-v*` release. Env: `CLAUDENOTCH_CONTROL_JSON` overrides the control server.

## CI
`.github/workflows/windows.yml` ("Windows app"): runs on pushes of `win-v*` tags, PRs touching `windows/**`, and manual dispatch, on `windows-latest`: `npm install`, `npm test`, `npm run dist`, uploads the installer artifact, and creates a GitHub release for `win-v*` tags. Plain pushes to `main` do not trigger it. `.github/workflows/mac.yml` ("Mac app"): on pushes to `main` touching the Mac sources, and manual dispatch, builds a universal app and uploads `ClaudeNotch-mac.zip` to the rolling `mac-latest` release. It does not run tests.

## Env var names
`CLAUDENOTCH_SRC`, `SIGN_IDENTITY`, `INSTALL`, `CLAUDENOTCH_SIGN_NAME`, `CLAUDENOTCH_CONTROL_JSON`. The app removes `CLAUDE_CODE_*`, `CLAUDECODE`, `CLAUDE_PID`, `CLAUDE_EFFORT` from the child `claude` environment.
