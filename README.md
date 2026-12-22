# Claude Notch

An app for **Mac and Windows** that lives at the top-centre of your screen like a Dynamic Island. Press a hotkey, type or dictate a task, and Claude does it on your computer. If Claude needs you or can't finish, the island tells you, and you can keep talking to it.

It grows out of the notch, shows what Claude is doing, and stays out of the way when it isn't.

## Install

You need [Claude Code](https://claude.com/claude-code) installed and signed in (a Claude subscription is enough). Then pick your system. Each command checks what is missing and tells you what to do.

**Mac** (macOS 14 or newer). Paste in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main/scripts/install-mac.sh | bash
```

It builds the app on your Mac and installs it to `~/Applications`. Run it again any time to update. First launch asks for Screen Recording and Accessibility once.

**Windows** (Windows 10 or 11). Paste in PowerShell:

```powershell
irm https://raw.githubusercontent.com/ShreyasK06/ClaudeNotch/main/scripts/install-windows.ps1 | iex
```

It downloads the latest installer from [Releases](https://github.com/ShreyasK06/ClaudeNotch/releases) and runs it. The Windows app is an early preview: it is not code-signed yet, so SmartScreen may ask you to choose "More info", then "Run anyway".

Prefer to read a script before running it? Both are in [`scripts/`](scripts/). Then press **Ctrl+Option+S** (Mac) or **Ctrl+Alt+S** (Windows).

## Or set it up with one prompt (Mac)

Open [Claude Code](https://claude.com/claude-code) in any folder and paste this. Claude Code will do the whole setup and ask you before each command.

````text
Set up Claude Notch on this Mac, end to end. Do these in order, and tell me about anything that fails instead of skipping it:

1. Prerequisites: confirm macOS 14 or newer, that `claude` is on my PATH, and that the Xcode Command Line Tools are installed (`xcode-select -p`). If they are missing, run `xcode-select --install` and wait for me.
2. DeskDive: if `~/.local/bin/deskdive` does not exist, install it with `curl -fsSL https://raw.githubusercontent.com/lymvista/DeskDive/main/scripts/install.sh | sh`. Then run `~/.local/bin/deskdive doctor --json` and fix any failing check that has a `fix` command. Ignore the optional Python worker checks.
3. Connect DeskDive to Claude Code with its own HUD hidden (Claude Notch has its own): `claude mcp add --scope user deskdive -- ~/.local/bin/deskdive mcp --headless`. If a `deskdive` MCP entry already exists, keep it and just make sure its args end with `mcp --headless`. Do not touch any other MCP servers or settings.
4. Build and install the app: `git clone https://github.com/ShreyasK06/ClaudeNotch.git ~/ClaudeNotch` (if that folder already exists, `git pull` in it instead), then `cd ~/ClaudeNotch && INSTALL=1 scripts/build-app.sh`, then `open ~/Applications/ClaudeNotch.app`.
5. Launch at login: `~/Applications/ClaudeNotch.app/Contents/MacOS/ClaudeNotch --login on`.
6. Permissions: Claude Notch opens a short checklist the first time it runs (Screen Recording and Accessibility). Tell me to click **Allow…** on each row, switch on **Claude Notch** in the System Settings pane that opens, and wait for me to confirm. Then verify with `open -n ~/Applications/ClaudeNotch.app --args --permissions /tmp/notch-perms.json && sleep 2 && cat /tmp/notch-perms.json`, which should show both as true.
7. Verify and report: `claude mcp list` shows deskdive as Connected, `~/Applications/ClaudeNotch.app/Contents/MacOS/ClaudeNotch --login status` says enabled, and the app is running. Then tell me to press Ctrl+Option+S and try "open Notes".
````

That's it. When it finishes, press **Ctrl+Option+S**.

## How Claude can do things on your computer, through your Claude Code subscription

```
You ─▶ Claude Notch ─▶ claude -p ─▶ DeskDive ─▶ your screen, mouse and keyboard
        (this app)     (your Claude    (MCP tool:
                        Code login)     eyes + hands)
```

- **Your Claude Code subscription is the brain.** Claude Notch runs the `claude` command in headless mode (`claude -p`), which uses whatever account Claude Code is signed in with (run `claude` and `/login` once). There is no API key to create and no separate bill; the work counts against your Claude plan's usage limits like any other Claude Code use.
- **DeskDive is the eyes and hands.** [DeskDive](https://github.com/lymvista/DeskDive) is a small command-line tool that Claude Code talks to through MCP. It lets Claude take screenshots, move the mouse, click, type, scroll, switch windows and launch apps. In MCP mode Claude itself does all the reasoning, so DeskDive needs no model API keys.
- **Claude Notch is the front door.** It starts Claude with *only* DeskDive's tools, shows what it is doing in the notch, tells you when it needs you, and keeps the conversation so you can follow up.

So the answer to "can it do anything on my computer?" is: **anything you could do yourself with a mouse and keyboard in the apps you already have**. Open apps, click through websites in your own browser, fill in forms, move files in Finder, copy between apps, change settings, work in apps that have no API or automation support. Because it works through the screen, it can be slower than a script, and it can misread a screen, which is why it reports back instead of assuming.

To make Claude do more, just ask in plain words. To make it better at a repeated job, tell it how in the task ("use my Chrome profile", "the file is in Downloads").

## Requirements
- macOS 14 or newer (built for notched MacBooks; works without a notch too)
- [Claude Code](https://claude.com/claude-code) installed and signed in with a Claude subscription (`claude` on your PATH, e.g. `/opt/homebrew/bin/claude`)
- [DeskDive](https://github.com/lymvista/DeskDive) installed and added to Claude Code as an MCP server named `deskdive`. Claude Notch runs Claude with full permissions (no tool prompts). DeskDive is only needed for tasks that use your screen; without it, Claude can still code and use files.
- Swift toolchain to build (the Xcode Command Line Tools are enough)

## Manual install
If you would rather not use the prompt above:
```sh
# 1. DeskDive
curl -fsSL https://raw.githubusercontent.com/lymvista/DeskDive/main/scripts/install.sh | sh
~/.local/bin/deskdive doctor --json
claude mcp add --scope user deskdive -- ~/.local/bin/deskdive mcp --headless

# 2. Claude Notch
git clone https://github.com/ShreyasK06/ClaudeNotch.git && cd ClaudeNotch
INSTALL=1 scripts/build-app.sh          # builds and copies to ~/Applications/ClaudeNotch.app
open ~/Applications/ClaudeNotch.app
~/Applications/ClaudeNotch.app/Contents/MacOS/ClaudeNotch --login on   # optional: launch at login
```
(DeskDive v0.4+ also has `deskdive connect claude-code`; `claude mcp add` works with every version.)

### Dictation (Wispr Flow, macOS Dictation)
When the island opens for typing it becomes the frontmost app, so dictation tools type into its box, and it hands focus back to your previous app when it closes. It also has a standard Edit menu, because Wispr Flow inserts text by pasting with Cmd+V and a menu-bar-only app otherwise ignores that shortcut.

### macOS permissions
**What the app does if a permission is missing:** it checks both permissions before every task. If one is missing it does not start the task: it tells you, opens the setup (and the exact System Settings pane), keeps your task, and starts it by itself the moment you grant the permission. If macOS says a permission is on but screen capture still fails (a stale entry), the chat window shows a **Repair permissions** button that forgets the stale entry, restarts the app and asks again once.
 (one time)
Claude controls the screen through DeskDive, which runs as a child of Claude Notch, so macOS attributes the screen capture and input to **Claude Notch**. That is the only app you need to allow (not Terminal, not `claude`, not DeskDive).

The first time it opens, Claude Notch shows a small checklist in its chat window and asks macOS itself, so it appears in the right list:
1. **Screen Recording**: click **Allow…**, then switch on *Claude Notch* in System Settings > Privacy & Security > Screen & System Audio Recording.
2. **Accessibility**: same, in Privacy & Security > Accessibility.

The checklist updates live and disappears once both are on. If a switch is on but the row still says not granted, click **Restart Claude Notch**. Reopen the checklist any time from the menu-bar icon > **Permissions…**, and check from a terminal with `open -n ~/Applications/ClaudeNotch.app --args --permissions /tmp/p.json; cat /tmp/p.json`.

**You grant once, and it sticks.** macOS remembers a grant by the app's code-signing identity. `scripts/build-app.sh` signs every build with the same local certificate ("Claude Notch Local Signing", created automatically on first build, stored in your login keychain, never leaves your Mac), so the grant survives rebuilds, updates and restarts. If no certificate can be created it falls back to an ad-hoc signature and prints a warning; in that case macOS treats every rebuild as a new app and asks again.
macOS may also occasionally show its own "allow screen recording?" confirmation (Apple's periodic reminder). Click Allow; that is separate from the grant above.

The hotkeys themselves need no permission. The app is not notarized, so macOS may ask you to approve it the first time you open it (right-click > Open, or System Settings > Privacy & Security > Open Anyway).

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

## Safety and privacy
- Claude gets only DeskDive tools: no shell, no file edits. DeskDive keeps its own confirmation for destructive actions; leave that on.
- **Claude sees your screen.** Screenshots DeskDive takes are sent to Claude as part of the conversation, like anything else you give Claude Code. Don't run tasks while sensitive things (passwords, private messages) are on screen, and don't ask it to type secrets for you.
- The Mac must be awake and unlocked; a sleeping or locked display makes DeskDive fail.
- Mis-heard dictation can start a wrong task. You can always press **Stop**.
- The app strips `CLAUDE_CODE_*` variables before starting `claude`, so launching it from inside another Claude Code session doesn't change Claude's behaviour.

## Develop
```sh
scripts/test.sh                 # swift-testing; works with only the Command Line Tools
scripts/build-app.sh            # build/ClaudeNotch.app, signed with a stable local identity (see permissions above)
.build/debug/ClaudeNotch --snapshot running out.png   # render a state offscreen (input|running|attention|done)
```
Layout: `Sources/ClaudeNotchCore` (stream parsing, the `claude` command line, tested), `Sources/ClaudeNotch` (agent, island, chat, hotkeys).

## History
This repo started as `claude-hotkey`, a Hammerspoon script. The native app replaced it. The last Hammerspoon version is tagged [`hammerspoon-final`](../../tree/hammerspoon-final).

## Windows (early preview)
A separate Windows app lives in [`windows/`](windows/). It is an Electron app with the same island, chat window, `STATUS:` follow-up rule and `--resume`, using a Windows desktop-control MCP server (default: [Windows-MCP](https://pypi.org/project/windows-mcp/) through `uvx`) in place of DeskDive. Shell tools are blocked so Claude can only see and click.

Status: the shared logic and UI are tested, and the full flow was run on a Mac against DeskDive. It has **not** yet been run on Windows. Build an installer with `cd windows && npm install && npm run dist`, or take it from the "Windows app" GitHub Action. Needs Claude Code signed in, and `uv` installed for the default control server (`winget install --source winget astral-sh.uv`; the plain `winget install astral-sh.uv` can fail with a Microsoft Store certificate error). To use a different control server, edit the settings file from the tray menu.

**Windows troubleshooting**
- *"Electron failed to install correctly" on `npm start`:* on some PCs Electron's download unpacks silently to an almost empty folder. Skip building from source and use the installer from the "Windows app" GitHub Action (or a Release, when one is published) instead. Workaround if you must build: extract the cached Electron zip (`%LOCALAPPDATA%\electron\Cache`) into `node_modules\electron\dist` and create `node_modules\electron\path.txt` containing `electron.exe`.
- *"could not start the desktop-control tool":* `uv` is missing or the app was started before it was installed. Install it with `winget install --source winget astral-sh.uv`, then restart Claude Notch.

## Speed
Claude is started with only DeskDive loaded (`--strict-mcp-config`, no slash commands, project settings only). Startup drops from about 4s to about 1.5s. If DeskDive isn't found in `~/.local/bin`, `/opt/homebrew/bin` or `/usr/local/bin`, it falls back to the normal setup.

## License
MIT
