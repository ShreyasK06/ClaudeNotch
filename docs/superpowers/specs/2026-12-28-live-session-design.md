# Live session: an agent that stays until you close it

## Intent
Ctrl+Option+S is an on/off switch. While on, Claude stays at the top of the screen and can be
given tasks and additions at any time, including while it is working. It behaves like one
Claude Code session.

## Goals
- The island stays up from shortcut press to close, through any number of tasks.
- Typing is always possible, also mid-task.
- One Claude process per session, with memory of everything said in it.
- The user's normal Claude Code setup (skills, MCP servers, settings, CLAUDE.md) is loaded.

## Non-goals
- Acting without being asked (watching the screen, schedules).
- A separate agent cursor or working on screen alongside the user.
- Always-listening voice, or spoken replies.
- The Windows app. Mac only for this change.

## Approaches
| Approach | Trade-off | |
|---|---|---|
| A. One live `claude -p` process with stream-json input | Least new code, keeps the UI | **Chosen** |
| B. Real Claude Code in a terminal panel | Full feature set, loses the island design | |
| C. Agent SDK helper program | Documented interrupt, adds a second runtime; SDK terms restrict claude.ai login in third-party products | |

Checked on 2026-12-28 (CLI 2.1.358): a message sent during a tool call was folded into the
same turn, the process stayed alive after the result, and a follow-up used the same session.

## Behaviour
| Action | Result |
|---|---|
| Shortcut while off | Island appears, input focused, new session starts |
| Send while idle | New task |
| Send while working | Added to the running session; shown in the island and chat at once |
| Task finishes | Answer shows in the island, which stays up with the input ready |
| Stop button | Current task ends, agent stays on (process killed, next message resumes the session) |
| Shortcut while on, or the whole message is "stop" or "close" | Session and task end, island hides |
| Process dies unexpectedly | Island says so and stays; next message resumes the session |

- Idle: a slim bar at the notch. It takes the keyboard only when opened or clicked.
- Esc returns the keyboard to the previous app. It no longer closes anything.
- The 8 second auto-hide is removed. Every turn still ends with the STATUS line.
- Ctrl+Option+C still opens the chat window.

## Setup loaded into the session
Drop `--strict-mcp-config`, `--disable-slash-commands` and `--setting-sources project`.
Add DeskDive with `--mcp-config` (headless) on top of the user's servers.
Keep `--dangerously-skip-permissions`: connected tools such as Gmail and Drive run without asking.
If user hooks block or delay a headless session, fix that case rather than dropping user settings.

## Tap to talk (Wispr Flow)
Ctrl+Option+V starts dictation; pressing it again stops and sends. It works mid-task, and turns
the agent on first if it is off.

- Start: focus the island's box, then open `wispr-flow://start-hands-free`.
- Stop: open `wispr-flow://stop-hands-free`, wait for Flow to paste, send, give focus back.
- If no text arrives within a few seconds, say so and send nothing.
- Without Wispr Flow installed, say so; typing still works.

The links are registered by Wispr Flow 1.6.1959 on this Mac but are not officially documented,
so an update could break them. Not yet tried. Test first; the fallback is sending Flow's
hands-free hotkey.

## Sharing the keyboard
The agent types with the real keyboard, and Flow pastes into whatever is focused. While the
island's box has focus (typing or talking), hold the agent's screen actions with a PreToolUse
hook on DeskDive tools that waits until focus is released. Code and file work continues. An
action already under way still finishes. Not yet tested; if the hook cannot do this, the
limit is that keystrokes can cross, and the user is told.

## Left to the builder
Island sizes and animation, how queued messages are marked, process lifecycle code.

## Done when
On the installed app: open, run a task, add to it mid-task, give a second task, press Stop on a
third, send another message, close with the shortcut, and confirm no `claude` process is left.
Also: dictate one task and one mid-task addition with a real microphone (needs the user).
Unit tests cover command arguments, input encoding, close words and multiple results per process.
