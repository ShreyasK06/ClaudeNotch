'use strict';
// Pure logic shared by the app and its tests (no Electron here). Ported from the macOS Swift core.

const SYSTEM_PROMPT =
  "You are controlling the user's Windows PC through the connected desktop-control tools. " +
  'Keep the final answer short. ' +
  'Your final message MUST begin with exactly one status line, then the answer. ' +
  "'STATUS: DONE' only if you verified the task is fully complete on screen. " +
  "'STATUS: NEEDS_INPUT' if you need a decision, login, permission or any answer from the user: " +
  'ask the specific question right after the line, and never guess past a blocker. ' +
  'If your message asks the user anything or waits on them, it is NEEDS_INPUT, never DONE. ' +
  "'STATUS: INCOMPLETE' if you could not finish for any other reason: say what is done, what is not, and why.";

/** Default desktop-control server. Shell tools are blocked so Claude can only see and click, not run commands. */
const DEFAULT_CONTROL = {
  name: 'windows-mcp',
  command: 'uvx',
  args: ['windows-mcp', 'serve'],
  blockedTools: ['Shell', 'Powershell'],
};

/** Arguments after the claude executable. Only the control server's tools are allowed. */
function buildArgs({ task, sessionId, control = DEFAULT_CONTROL }) {
  const args = ['-p', '--output-format', 'stream-json', '--verbose', `--allowedTools=mcp__${control.name}__*`];
  for (const t of control.blockedTools || []) args.push(`--disallowedTools=mcp__${control.name}__${t}`);
  args.push('--append-system-prompt', SYSTEM_PROMPT);
  const config = { mcpServers: { [control.name]: { type: 'stdio', command: control.command, args: control.args || [], env: {} } } };
  args.push('--strict-mcp-config', '--mcp-config', JSON.stringify(config), '--disable-slash-commands', '--setting-sources', 'project');
  if (sessionId) args.push('--resume', sessionId);
  args.push('--', task);
  return args;
}

/** Splits the leading "STATUS: X" line off the final message. Missing or unknown marker = incomplete, never "done". */
function splitStatus(text) {
  const t = text.replace(/^\s+/, '');
  if (!/^status:/i.test(t)) return ['incomplete', text];
  const after = t.slice('status:'.length);
  const nl = after.indexOf('\n');
  const firstLine = (nl === -1 ? after : after.slice(0, nl)).trim();
  const rest = nl === -1 ? '' : after.slice(nl);
  const m = firstLine.match(/^(\S+)(?:\s+([\s\S]*))?$/);
  if (!m) return ['incomplete', text];
  const outcome = { DONE: 'done', NEEDS_INPUT: 'needs_input', INCOMPLETE: 'incomplete' }[m[1].toUpperCase()];
  if (!outcome) return ['incomplete', text];
  const sameLine = m[2] ? m[2] + '\n' : '';
  return [outcome, (sameLine + rest).trim()];
}

const VERBS = [
  [/snapshot|screenshot|observe|state|scrape|read/i, 'Looking at the screen'],
  [/click|select|press-?button/i, 'Clicking'],
  [/type|text|input|edit/i, 'Typing'],
  [/shortcut|key|hotkey/i, 'Pressing keys'],
  [/scroll/i, 'Scrolling'],
  [/drag/i, 'Dragging'],
  [/move|mouse/i, 'Moving the mouse'],
  [/wait/i, 'Waiting'],
  [/app|launch|window|focus|open/i, 'Switching apps'],
];

/** Plain-words description of one tool call, or null when it is not worth showing. */
function describe(toolName) {
  const m = /^mcp__[^_]+(?:[^_]|_(?!_))*__(.+)$/.exec(toolName);
  if (!m) return null;
  for (const [re, label] of VERBS) if (re.test(m[1])) return label;
  return 'Working…';
}

/** One line of `claude -p --output-format stream-json`. Null when it is not worth showing. */
function parseLine(line) {
  let obj;
  try { obj = JSON.parse(line); } catch { return null; }
  if (!obj || typeof obj.type !== 'string') return null;
  if (obj.type === 'result') {
    const text = typeof obj.result === 'string' ? obj.result : '';
    const sessionId = obj.session_id || null;
    if (obj.is_error === true) return { kind: 'error', text, sessionId };
    let [outcome, body] = splitStatus(text);
    // Out of turns or budget: whatever the text claims, the work is not finished.
    if (obj.subtype && obj.subtype !== 'success') outcome = 'incomplete';
    return { kind: 'result', text: body, outcome, sessionId };
  }
  if (obj.type === 'assistant' && obj.message && Array.isArray(obj.message.content)) {
    for (const block of obj.message.content) {
      if (block.type === 'tool_use' && typeof block.name === 'string') {
        const text = describe(block.name);
        if (text) return { kind: 'step', text };
      }
    }
  }
  return null;
}

/** Turn a cryptic control-server failure into an actionable message. Returns null when it is not one. */
function friendlyError(text, control = DEFAULT_CONTROL) {
  if (/failed to connect|connection closed|mcp server.*(fail|error)|spawn .* enoent/i.test(text || '')) {
    return `Claude could not start the desktop-control tool ("${control.name}"), so it can't see or control your PC yet.\n\n` +
      `Most often \`${control.command}\` is not installed or not on PATH for this app. Install uv with ` +
      '`winget install --source winget astral-sh.uv`, sign out and in (or restart Claude Notch) so it picks up the new PATH, then try again.';
  }
  return null;
}

/** winget installs uv under WinGet\\Packages\\astral-sh.uv_*, which is not on PATH until you sign out and in. Find it. */
function findWingetToolDirs(localAppData, fs, join, prefix = 'astral-sh.uv') {
  const root = join(localAppData, 'Microsoft', 'WinGet', 'Packages');
  try {
    return fs.readdirSync(root).filter((n) => n.toLowerCase().startsWith(prefix.toLowerCase())).map((n) => join(root, n));
  } catch { return []; }
}

module.exports = { findWingetToolDirs, friendlyError, SYSTEM_PROMPT, DEFAULT_CONTROL, buildArgs, splitStatus, describe, parseLine };
