# Autonomous Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Claude Notch runs any task end to end with no tool-permission blocks, plans first, delegates to subagents, and only asks the user real design questions.

**Architecture:** All behavior lives in `ClaudeNotchCore` (`ClaudeCommand`, `StreamParser`) so it is unit-tested; `Agent.swift` only consumes it. Permissions are settled by CLI flag because the run is headless (`claude -p`).

**Tech Stack:** Swift, SwiftPM, swift-testing (`@Test`, `#expect`).

**Spec:** `docs/superpowers/specs/2026-12-22-autonomous-mode-design.md`

## Global Constraints

- Full bypass: `--dangerously-skip-permissions`; no allow/deny lists.
- Final message must still begin with `STATUS: DONE | NEEDS_INPUT | INCOMPLETE` (existing contract; `NEEDS_INPUT` is how design questions reach the user).
- New projects go in `~/Projects/<short-name>`; working directory is `~/Projects`.
- macOS permission card and `PermissionModel` are unchanged.
- Design call revised from spec: keep the three DeskDive startup flags (`--strict-mcp-config`, `--disable-slash-commands`, `--setting-sources project`). Built-in Bash/Edit/Agent tools are unaffected by them, and skipping user settings keeps user hooks (which can block headless runs) from interfering.

## Review Focus

- Task text containing quotes, `$`, newlines still reaches claude intact after the last `--` (existing test must keep passing).
- `~/Projects` missing on first run: it is created, not an error.
- Unknown tool names (e.g. `Read`, `Grep`) show no step rather than noise.
- A tool call with missing/odd `input` (nil, no `description`) must not crash `describe`.
- Resuming a session (`--resume`) still works with the bypass flag present.

---

### Task 1: Bypass flag, prompt, working directory (ClaudeNotchCore)

**Files:**
- Modify: `Sources/ClaudeNotchCore/Core.swift` (`ClaudeCommand`, lines ~98-129)
- Test: `Tests/ClaudeNotchCoreTests/CoreTests.swift`

**Interfaces:**
- Produces: `ClaudeCommand.workingDirectory(home: URL) -> URL` (returns `home/Projects`, creating it if missing); `ClaudeCommand.systemPrompt` extended.

- [ ] **Step 1: Write failing tests**

In `CoreTests`: update `argumentsKeepTaskIntactAndResume` to `#expect(a.contains("--dangerously-skip-permissions"))` and `#expect(!a.contains { $0.hasPrefix("--allowedTools") })`. Add:
  - `promptPlansDelegatesAndAllowsQuestions`: `systemPrompt` contains `"plan"`, `"subagent"`, `"~/Projects"`, and `"NEEDS_INPUT"`.
  - `workingDirectoryCreatesProjects`: using a temp dir as `home`, `workingDirectory(home:)` returns `home/Projects` and that directory exists afterwards; calling twice does not fail.
  - `resumeStillWorksWithBypass`: `arguments(task:"x", sessionID:"abc")` contains `--resume` followed by `abc` and `--dangerously-skip-permissions`.

- [ ] **Step 2: Run `swift test` and confirm the new/changed tests fail**

Expected: failures on the missing flag and `workingDirectory`.

- [ ] **Step 3: Implement in `Core.swift`**

Replace `--allowedTools=mcp__deskdive__*` with `--dangerously-skip-permissions` in `arguments`; update its doc comment (no longer DeskDive-only). Extend `systemPrompt` with: plan briefly before acting; delegate independent pieces to subagents; never ask for permission, ask the user only for genuine design decisions or missing information (answer with `STATUS: NEEDS_INPUT`); create new projects in `~/Projects/<short-name>`; verify before `STATUS: DONE`. Add `workingDirectory(home:)` using `FileManager.createDirectory(withIntermediateDirectories: true)`.

- [ ] **Step 4: Run `swift test`; expect all pass**

- [ ] **Step 5: Commit** `git add Sources Tests && git commit -m "feat: autonomous mode flag, prompt and projects directory"`

### Task 2: Step descriptions and Agent wiring

**Files:**
- Modify: `Sources/ClaudeNotchCore/Core.swift` (`StreamParser.describe`, line ~48)
- Modify: `Sources/ClaudeNotch/Agent.swift:178` (`currentDirectoryURL`)
- Test: `Tests/ClaudeNotchCoreTests/CoreTests.swift`

**Interfaces:**
- Consumes: `ClaudeCommand.workingDirectory(home:)` from Task 1.
- Produces: `describe(tool:input:)` returns, for non-DeskDive tools: `Agent`/`Task` -> `"Delegating: <input.description>"` (or `"Delegating"` if absent); `TodoWrite` -> `"Planning"`; `Bash` -> `"Running a command"`; `Write`/`Edit` -> `"Editing <last path component of input.file_path>"` (or `"Editing a file"` if absent); anything else -> `nil` (DeskDive behavior unchanged).

- [ ] **Step 1: Write failing test** `autonomousStepDescriptions` asserting each mapping above, including: `Agent` with `{"description":"Build the API"}` -> `"Delegating: Build the API"`; `Agent` with nil input -> `"Delegating"`; `Edit` with `{"file_path":"/a/b/main.swift"}` -> `"Editing main.swift"`; `Read` -> `nil`; and one full `type:"assistant"` stream line with a `Bash` tool_use parses to `.step("Running a command")`.
- [ ] **Step 2: Run `swift test`; expect the new test fails**
- [ ] **Step 3: Implement the mappings in `describe` before the final `return nil`; in `Agent.launch` set `p.currentDirectoryURL = ClaudeCommand.workingDirectory(home: FileManager.default.homeDirectoryForCurrentUser)`**
- [ ] **Step 4: Run `swift test`; expect all pass**
- [ ] **Step 5: Rebuild and smoke test.** Run `scripts/build-app.sh`, relaunch the app, give it "make a tiny hello-world web page project". Expected: island shows Planning/Running a command steps, a folder appears under `~/Projects`, no permission denial.
- [ ] **Step 6: Commit** `git add Sources Tests docs && git commit -m "feat: show plan and subagent steps, run in ~/Projects"`
