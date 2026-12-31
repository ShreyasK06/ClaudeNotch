# Overview

## Purpose
Let a Claude Code subscription act on your own computer from a floating on-screen agent: "anything you could do yourself with a mouse and keyboard in the apps you already have" (`README.md`). No API key: it drives the `claude` CLI, which uses the signed-in Claude Code account.

## Stack
- **Mac app:** Swift 5.9 package, macOS 14+ (`Package.swift`). Targets: `ClaudeNotchCore` (library), `ClaudeNotch` (executable, AppKit + SwiftUI + Carbon hotkeys), `ClaudeNotchCoreTests` (swift-testing). Bundle id `io.github.shreyask06.claudenotch`, version 1.1, menu-bar-only app (`LSUIElement`) (`Resources/Info.plist`).
- **Brain:** `claude -p` with stream-json in and out (`Sources/ClaudeNotchCore/Core.swift`).
- **Eyes and hands (Mac):** DeskDive, an external CLI added as an MCP server in headless mode.
- **Optional dictation:** Wispr Flow via its undocumented `wispr-flow://` links (`Sources/ClaudeNotch/Dictation.swift`).
- **Windows preview:** Electron 33 + electron-builder (NSIS installer), Node test runner (`windows/package.json`); default control server Windows-MCP through `uvx` (`windows/src/core.js`).

## Install paths (README)
- Mac: `scripts/install-mac.sh` (curl | bash) checks prerequisites, optionally installs DeskDive, downloads the prebuilt app from the `mac-latest` release, signs it locally and installs to `~/Applications`.
- Mac alternative: a one-prompt setup pasted into Claude Code, or the manual steps in the README.
- Windows: `scripts/install-windows.ps1` downloads the latest `win-v*` release installer.

## Status
- Mac app is the main product; the live-session design (one process per session, additions mid-task) landed via PR #2 (`docs/superpowers/specs/2026-12-28-live-session-design.md`, latest commit message).
- Windows app is an early preview: per README, the shared logic is tested and the flow was run on a Mac against DeskDive, but it has not been run on Windows. It lacks the live session, orb and dictation.
- The app is not notarized; Windows installer is not code-signed (README).
- History: the repo started as `claude-hotkey`, a Hammerspoon script, tagged `hammerspoon-final` (README).

## Safety posture (README)
Claude runs with `--dangerously-skip-permissions` and the user's full Claude Code setup; screenshots go to Claude; the Mac must be awake and unlocked. The Windows build instead allows only the control server's tools and blocks its Shell/Powershell tools.
