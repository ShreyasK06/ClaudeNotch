# Glossary

- **Island / orb:** the floating on-screen agent (orb + text box + cards) on Mac; a top-of-screen bar on Windows. `IslandMode`: hidden, ready, running, attention, done.
- **Session:** one Claude Code session (one `claude` process on Mac) from turning the agent on until it is turned off. Resumable by session id.
- **STATUS line:** `STATUS: DONE`, `STATUS: NEEDS_INPUT` or `STATUS: INCOMPLETE` at the start of every final answer.
- **Attention:** amber state with a sound; Claude needs input or didn't finish.
- **Queued:** messages written to Claude's stdin but not yet confirmed read (`consumed` replay event).
- **Step:** a plain-words description of a tool call, shown on the working card.
- **DeskDive:** external CLI/MCP server giving Claude screenshots and mouse/keyboard on the Mac.
- **Hold file:** `~/Library/Application Support/ClaudeNotch/hold`; exists while the app has the keyboard, pausing DeskDive calls.
- **Control server (Windows):** the desktop-control MCP server, default Windows-MCP via `uvx`.
- **Repair permissions:** `tccutil reset` of both grants plus relaunch, for stale macOS permission entries.
