# Claude Notch

A Mac app that lives at the top-centre of your screen like a Dynamic Island. Press a hotkey, type or dictate a task, and Claude does it on your Mac through [DeskDive](https://github.com/lymvista/DeskDive). If Claude needs you or can't finish, the island tells you, and you can keep talking to it.

It grows out of the notch, shows what Claude is doing, and stays out of the way when it isn't.

## Requirements
- macOS 14 or newer (built for notched MacBooks; works without a notch too)
- [Claude Code](https://claude.com/claude-code) installed and signed in (`claude` on your PATH, e.g. `/opt/homebrew/bin/claude`)
- **DeskDive** installed and added to Claude Code as an MCP server named `deskdive`. Claude Notch only allows `mcp__deskdive__*` tools, so without it Claude can't touch your screen.
- Swift toolchain (Xcode Command Line Tools is enough) to build

## Install
```sh
git clone https://github.com/ShreyasK06/ClaudeNotch.git && cd ClaudeNotch
INSTALL=1 scripts/build-app.sh      # builds and copies to ~/Applications/ClaudeNotch.app
open ~/Applications/ClaudeNotch.app
```
The app is ad-hoc signed. It needs no Accessibility permission for its hotkeys; DeskDive has its own permission needs (Accessibility, Screen Recording).

## Use
| | |
|---|---|
| **Ctrl+Option+S** | Open the island input (press again to hide) |
| **Ctrl+Option+C** | Open the chat window |
| Sparkle icon in the menu bar | Ask, open chat, new conversation, **Launch at Login** toggle, quit |

- **Working:** a faint glowing edge, bouncing dots, the current step and **Stop**. A running task is never hidden.
- **Needs you / not finished:** the island turns amber, plays a sound, shows Claude's question and a reply box, and stays until you dismiss it.
- **Done:** green check, then it tucks itself away after 8 seconds.
- **Chat window:** the whole thread, with markdown, timestamps and a live activity list. Every message continues the same Claude session (`claude --resume`), and the thread is saved in `~/Library/Application Support/ClaudeNotch/` so you can quit and pick up later. **New chat** starts over.

### How it knows a task is really finished
Claude must end its final message with `STATUS: DONE`, `STATUS: NEEDS_INPUT` or `STATUS: INCOMPLETE`. Only DONE counts as finished. A missing marker, an error, hitting the turn limit, or the process exiting without an answer are all treated as **not finished**, never as done.

### Launch at login
Toggle it from the menu-bar icon, or `ClaudeNotch --login on|off|status` (run the binary inside the installed `.app`). It uses the system login-item API, so it also appears in System Settings > General > Login Items; macOS may ask you to approve it there.

### Scripting
`claudenotch://ask?text=...&continue=1` and `claudenotch://chat`.

## Safety
Claude gets only DeskDive tools: no shell, no file edits. DeskDive keeps its own confirmation for destructive actions; leave that on. The app strips `CLAUDE_CODE_*` variables before starting `claude`, so launching it from inside another Claude Code session doesn't change Claude's behaviour.

## Develop
```sh
scripts/test.sh                 # swift-testing; works with only the Command Line Tools
scripts/build-app.sh            # build/ClaudeNotch.app
.build/debug/ClaudeNotch --snapshot running out.png   # render a state offscreen (input|running|attention|done)
```
Layout: `Sources/ClaudeNotchCore` (stream parsing, the `claude` command line, tested), `Sources/ClaudeNotch` (agent, island, chat, hotkeys).

## History
This repo started as `claude-hotkey`, a Hammerspoon script. The native app replaced it. The last Hammerspoon version is tagged [`hammerspoon-final`](../../tree/hammerspoon-final).

## License
MIT
