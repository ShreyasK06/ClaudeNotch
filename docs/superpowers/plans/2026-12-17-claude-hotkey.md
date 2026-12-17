# Claude Hotkey Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A hotkey opens a prompt box; the typed or dictated task runs through headless Claude Code with DeskDive; a menu-bar item shows live steps and a stop button.

**Architecture:** A Hammerspoon (Lua) config split into small modules: a pure stream parser, a runner that spawns `claude -p` and streams events, a menu-bar view, and a prompt box. `init.lua` wires them to a hotkey. Logic modules are unit-tested with plain `lua`; the Hammerspoon glue is verified end to end by hand.

**Tech Stack:** Hammerspoon, Lua 5.4 (brew `lua`, tests only), Claude Code CLI (`claude -p --output-format stream-json`), DeskDive MCP.

**Spec:** `/Users/shreyaskakkar/claude-hotkey/DESIGN.md`

## Global Constraints

- Claude gets only DeskDive tools: `--allowedTools "mcp__deskdive__*"`; no shell, no file edits.
- DeskDive's destructive-action confirmation stays on.
- Local hotkey only; no phone or remote control.
- Hotkey is Fn+S if Hammerspoon can catch it, else Ctrl+Option+S.
- Wispr Flow needs no integration (it types into the prompt box).
- Spawn `claude` by absolute path (Hammerspoon's PATH lacks Homebrew/npm dirs).
- DeskDive session must be resumed automatically if paused.

## Review Focus

- Empty or whitespace-only task: do nothing, no run starts.
- Dictation containing quotes, `$`, backticks or newlines: passed as one argv element, never through a shell.
- Hotkey pressed while a run is active: does not start a second run; offers stop instead.
- Stop mid-run: process is killed, menu returns to idle, no "finished" notification.
- `claude` exits non-zero or prints non-JSON lines: failure notification, parser ignores junk, no crash.
- Hammerspoon reload while a run is active: child process is not left running.

---

### Task 1: Stream parser

**Files:**
- Create: `stream.lua`, `tests/stream_test.lua`

**Interfaces:**
- Produces: `stream.parse(line: string) -> {kind: "step"|"result"|"error"|"ignore", text: string?}`. `step` text is a short label like `deskdive: desktop_act`; `result` text is the final answer; `error` is a result event with `is_error`.

- [ ] **Step 1:** Run `git init` in `~/claude-hotkey`. Write `tests/stream_test.lua` (plain `assert`s) with tests: `assistant tool_use line -> step "deskdive: desktop_act"`, `result line -> result with text`, `result with is_error -> error`, `non-JSON line -> ignore`, `empty string -> ignore`.
- [ ] **Step 2:** Run `lua tests/stream_test.lua`. Expected: FAIL, module not found.
- [ ] **Step 3:** Implement `stream.parse` in `stream.lua`. Use a small JSON decode (`hs.json` in Hammerspoon, `dkjson`-style fallback passed in as `stream.decode` so tests inject their own). Strip the `mcp__` prefix and server name into the label format above.
- [ ] **Step 4:** Run `lua tests/stream_test.lua`. Expected: all pass.
- [ ] **Step 5:** `git add -A && git commit -m "feat: stream-json parser"`.

### Task 2: Runner (argv + process control)

**Files:**
- Create: `runner.lua`, `tests/runner_test.lua`

**Interfaces:**
- Consumes: `stream.parse`.
- Produces: `runner.build_args(task: string, claude_path: string) -> string[]` (argv table); `runner.start(task, claude_path, on_event, on_exit) -> handle` where `handle.stop()` terminates the process and `on_exit(code: integer, stopped: boolean)`; `runner.is_blank(task) -> boolean`.

- [ ] **Step 1:** Write tests: `build_args keeps task as one element even with quotes/$/newlines`; `build_args includes -p, --output-format stream-json, --verbose, --allowedTools mcp__deskdive__*`; `build_args appends a system prompt telling Claude to call session_resume if DeskDive reports paused`; `is_blank true for "", "  \n"`.
- [ ] **Step 2:** Run `lua tests/runner_test.lua`. Expected: FAIL.
- [ ] **Step 3:** Implement `build_args` and `is_blank`; implement `start` with `hs.task.new(claude_path, callback, stream_callback, args)`, buffering partial lines before calling `stream.parse`, and recording `stopped=true` when `stop()` is called. `start` is Hammerspoon-only and untested here (verified in Task 4).
- [ ] **Step 4:** Run `lua tests/runner_test.lua`. Expected: pass.
- [ ] **Step 5:** Commit `feat: runner`.

### Task 3: Menu bar, prompt box and wiring

**Files:**
- Create: `menubar.lua`, `prompt.lua`, `init.lua`
- Modify: `~/.hammerspoon/init.lua` (one line: `dofile(os.getenv("HOME").."/claude-hotkey/init.lua")`)

**Interfaces:**
- Consumes: `runner.start`, `runner.is_blank`, `stream.parse` events.
- Produces: `menubar.set_idle()`, `menubar.set_running(label: string)`, `menubar.push_step(text: string)` (keeps last 10), `menubar.set_result(text: string)`, with a menu item "Stop" bound to a callback passed to `menubar.new(on_stop)`; `prompt.ask(callback: fun(text: string))` using `hs.dialog.textPrompt`.

- [ ] **Step 1:** Implement `menubar.lua`: `hs.menubar` item, title `◦` idle / `●` running, menu shows last steps, final answer, and "Stop" (enabled only while running).
- [ ] **Step 2:** Implement `prompt.lua` and `init.lua`: bind hotkey; if a run is active, show the menu's stop option instead of a second prompt; otherwise `prompt.ask`, drop blank input, start the run, route events to the menu, send `hs.notify` on finish or error (none if stopped), and stop any live run in `hs.shutdownCallback`.
- [ ] **Step 3:** Resolve the absolute `claude` path once (`which claude` in a login shell) and store it as a constant at the top of `init.lua`.
- [ ] **Step 4:** Reload Hammerspoon. Expected: `◦` icon appears in the menu bar, no console errors.
- [ ] **Step 5:** Commit `feat: menu bar, prompt, hotkey wiring`.

### Task 4: Install, hotkey spike, end-to-end verification

**Files:**
- Create: `README.md` (setup, permissions, how to change the hotkey)

- [ ] **Step 1:** `brew install --cask hammerspoon`; open it; grant Accessibility; confirm DeskDive still has Screen Recording and Accessibility.
- [ ] **Step 2:** Spike: try Fn+S via `hs.eventtap` flagsChanged/keyDown detection. If it works reliably, use it; otherwise bind Ctrl+Option+S and note the result in the README.
- [ ] **Step 3:** End-to-end, with Wispr Flow: press the hotkey, dictate "open Chrome and tell me the title of the active tab". Expected: steps appear in the menu, Chrome comes up, a notification shows the answer.
- [ ] **Step 4:** Unhappy paths from Review Focus: blank prompt, quotes in the task, press hotkey mid-run, Stop mid-run, reload Hammerspoon mid-run (confirm no leftover `claude` process via `pgrep -fl "claude -p"`), run with DeskDive paused.
- [ ] **Step 5:** Commit `docs: README and verification notes`.

---

## Self-review

- Spec coverage: hotkey (T3/T4), prompt box (T3), live status (T3), stop (T2/T3), notification (T3), auto-resume (T2 system prompt, verified T4), DeskDive-only tools (T2), phone out of scope.
- Types consistent: `stream.parse` kinds match `runner.start`'s `on_event` and menubar methods; `handle.stop` used in `init.lua`.
- Review Focus items each map to a test (T1/T2) or a manual check (T4).
