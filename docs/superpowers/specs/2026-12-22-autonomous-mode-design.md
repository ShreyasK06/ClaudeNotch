# Claude Notch: autonomous mode (short design)

## Intent
Give Claude Notch a task like "make me a project" and have it finish the job without interrupting the user for tool permissions. It should plan first, delegate to subagents when useful, build, verify, and report. It may still stop to ask real design or follow-up questions.

## Goals
- No tool-permission denials or prompts. Bash, file edits, web, subagents and DeskDive all just work.
- Main agent writes a short plan before acting, delegates independent pieces to subagents, verifies the result.
- Design questions still surface through the existing `STATUS: NEEDS_INPUT` flow.
- Projects are created in their own folder, not loose in `~`.
- Island shows plan and subagent progress, not only DeskDive actions.

## Non-goals
- No per-command allow or deny list (user chose full bypass).
- No change to the macOS Screen Recording / Accessibility permission card.

## Anti-goals
- Asking permission for tools or routine implementation choices.
- Reporting DONE when work is unverified (existing rule stays).

## Constraints
- Runs headless via `claude -p`, so it can never prompt interactively. Permissions must be settled by flags.
- Full bypass means Claude can run any command as the user. Accepted by the user.

## Approaches
1. Full bypass with `--dangerously-skip-permissions`: chosen by the user. Simplest, nothing can block.
2. Broad allowlist plus deny list: safer, but could still hit an unlisted tool. Rejected by the user.

## Design (my calls marked)
- `ClaudeCommand.arguments`: replace `--allowedTools=mcp__deskdive__*` with `--dangerously-skip-permissions`. The DeskDive-only startup flags (`--strict-mcp-config`, `--disable-slash-commands`, `--setting-sources project`) would also restrict other tools and subagent definitions, so drop the ones that do. (my call)
- System prompt: add "plan briefly first; delegate independent work to subagents; ask the user only for genuine design decisions or missing information, never for permission; for new projects create `~/Projects/<short-name>`". (my call on folder)
- Working directory: start in `~/Projects` (created if missing) instead of `~`. (my call)
- `StreamParser.describe`: show `Agent`/`Task` as "Delegating: <description>", plan/todo as "Planning", Bash as "Running a command", Write/Edit as "Editing <file>". (my call)
- Tests in `ClaudeNotchCoreTests` updated for the new arguments and step descriptions.

## Left to the builder
Exact step wording, and whether any startup-speed flags can be kept.
