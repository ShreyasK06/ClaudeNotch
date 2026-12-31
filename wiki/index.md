# Claude Notch wiki (index)

**What this project is:** a desktop app that puts Claude on screen as a floating agent. A hotkey turns it on; you type or dictate a task and Claude does it on your computer. The Mac app (Swift/SwiftUI) runs one long-lived headless `claude -p` process per session, with DeskDive as an MCP server for screen, mouse and keyboard. A separate Windows preview (Electron) uses a Windows desktop-control MCP server instead.

Read this page first, then only the pages you need.

## Start here
- [overview.md](overview.md): purpose, stack, install paths, status.
- [architecture.md](architecture.md): how the app, `claude`, DeskDive and the UI fit; message and status flow.
- [how-to-run.md](how-to-run.md): build, test, install, Windows build, CLI flags.

## Components
- [components/core.md](components/core.md): `ClaudeNotchCore`, the tested pure logic (stream parsing, STATUS rule, CLI arguments, keyboard-hold hook).
- [components/mac-agent.md](components/mac-agent.md): `Agent.swift`, the session/process lifecycle, message queue, persistence, permission retry.
- [components/mac-ui.md](components/mac-ui.md): orb and cards, chat window, hotkeys, Wispr Flow dictation, focus/hold, permissions, menu bar, URL scheme.
- [components/windows-app.md](components/windows-app.md): the Electron preview in `windows/`.

## Reference
- [decisions.md](decisions.md): design choices and why.
- [glossary.md](glossary.md): project terms.
- [log.md](log.md): wiki change history (append-only).
