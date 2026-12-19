'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { buildArgs, splitStatus, describe, parseLine, friendlyError, findWingetToolDirs, DEFAULT_CONTROL } = require('../src/core');

test('status line decides the outcome', () => {
  assert.deepEqual(splitStatus('STATUS: DONE\n\nOpened it.'), ['done', 'Opened it.']);
  assert.deepEqual(splitStatus('  status: needs_input Which note?\nmore'), ['needs_input', 'Which note?\n\nmore']);
  assert.deepEqual(splitStatus('STATUS: INCOMPLETE\nGot halfway.'), ['incomplete', 'Got halfway.']);
});

test('missing or unknown status is never done', () => {
  assert.equal(splitStatus('All finished!')[0], 'incomplete');
  assert.equal(splitStatus('STATUS: MAYBE\nx')[0], 'incomplete');
  assert.equal(splitStatus('')[0], 'incomplete');
});

test('result lines', () => {
  const ok = parseLine(JSON.stringify({ type: 'result', subtype: 'success', result: 'STATUS: DONE\nok', session_id: 's1' }));
  assert.deepEqual(ok, { kind: 'result', text: 'ok', outcome: 'done', sessionId: 's1' });
  const limit = parseLine(JSON.stringify({ type: 'result', subtype: 'error_max_turns', result: 'STATUS: DONE\nok', session_id: 's1' }));
  assert.equal(limit.outcome, 'incomplete');
  const err = parseLine(JSON.stringify({ type: 'result', is_error: true, result: 'boom', session_id: 's2' }));
  assert.deepEqual(err, { kind: 'error', text: 'boom', sessionId: 's2' });
});

test('tool calls become plain-words steps', () => {
  const line = (name) => JSON.stringify({ type: 'assistant', message: { content: [{ type: 'tool_use', name, input: {} }] } });
  assert.equal(parseLine(line('mcp__windows-mcp__Snapshot')).text, 'Looking at the screen');
  assert.equal(parseLine(line('mcp__windows-mcp__Click')).text, 'Clicking');
  assert.equal(parseLine(line('mcp__windows-mcp__Type')).text, 'Typing');
  assert.equal(describe('Bash'), null);
  assert.equal(parseLine('not json'), null);
});

test('arguments only allow the control server and block shell tools', () => {
  const a = buildArgs({ task: 'hello', sessionId: null });
  assert.ok(a.includes('--allowedTools=mcp__windows-mcp__*'));
  assert.ok(a.includes('--disallowedTools=mcp__windows-mcp__Shell'));
  assert.ok(a.includes('--strict-mcp-config'));
  const cfg = JSON.parse(a[a.indexOf('--mcp-config') + 1]);
  assert.equal(cfg.mcpServers['windows-mcp'].command, DEFAULT_CONTROL.command);
  assert.equal(a[a.length - 1], 'hello');
  assert.equal(a[a.length - 2], '--');
  assert.ok(!a.includes('--resume'));
});

test('follow-ups resume the same session', () => {
  const a = buildArgs({ task: 'blue', sessionId: 'abc' });
  assert.equal(a[a.indexOf('--resume') + 1], 'abc');
});

test('control server failures get an actionable message', () => {
  assert.match(friendlyError('MCP server "windows-mcp" failed to connect ("Connection closed")'), /winget install --source winget astral-sh\.uv/);
  assert.equal(friendlyError('STATUS: DONE'), null);
  assert.equal(friendlyError(''), null);
});

test('finds uv where winget puts it', () => {
  const fs = require('node:fs'), os = require('node:os'), path = require('node:path');
  const base = fs.mkdtempSync(path.join(os.tmpdir(), 'cn-winget-'));
  const pk = path.join(base, 'Microsoft', 'WinGet', 'Packages');
  fs.mkdirSync(path.join(pk, 'astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe'), { recursive: true });
  fs.mkdirSync(path.join(pk, 'Other.Tool_x'), { recursive: true });
  const dirs = findWingetToolDirs(base, fs, path.join);
  assert.equal(dirs.length, 1);
  assert.match(dirs[0], /astral-sh\.uv_/);
  assert.deepEqual(findWingetToolDirs(path.join(base, 'nope'), fs, path.join), []);
});
