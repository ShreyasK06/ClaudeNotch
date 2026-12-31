# Wiki log

## [2026-12-31] ingest | Initial wiki built from the codebase
- Read: `README.md`, `Package.swift`, `Resources/Info.plist`, `.gitignore`, `.github/workflows/windows.yml`, `windows/package.json`.
- Code: `Sources/ClaudeNotchCore/Core.swift` (full), `Sources/ClaudeNotch/Agent.swift` (most), `main.swift`, `Island.swift`, `Chat.swift`, `Dictation.swift`, `Focus.swift`, `HotKey.swift`, `Permissions.swift` (outlines and key functions), `windows/src/core.js`, `windows/src/main.js` (most).
- Scripts: `scripts/build-app.sh`, `test.sh`, `install-mac.sh`, `install-windows.ps1`, `make-signing-identity.sh` (header).
- Docs: `docs/superpowers/specs/2026-12-28-live-session-design.md`, `docs/superpowers/specs/2026-12-22-autonomous-mode-design.md`; plans folder not read in detail.
- Tests: counted `@Test`s in `Tests/ClaudeNotchCoreTests/CoreTests.swift` and tests in `windows/test/core.test.js`.
- Not covered: `.claude-flow/` (local agent tooling state, not app code).

## [2026-12-31] ingest | Mac installer downloads a prebuilt app; added `mac.yml` build workflow
