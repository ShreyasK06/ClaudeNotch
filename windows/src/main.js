'use strict';
const { app, BrowserWindow, Tray, Menu, globalShortcut, ipcMain, screen, nativeImage, Notification, shell } = require('electron');
const { spawn, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { buildArgs, parseLine, friendlyError, findWingetToolDirs, DEFAULT_CONTROL } = require('./core');

if (!app.requestSingleInstanceLock()) app.quit();

// ---------- settings & storage ----------
const dataDir = () => app.getPath('userData');
const convoFile = () => path.join(dataDir(), 'conversation.json');
const settingsFile = () => path.join(dataDir(), 'settings.json');

function loadControl() {
  // Edit settings.json (or set CLAUDENOTCH_CONTROL_JSON) to point at a different desktop-control MCP server.
  try {
    if (process.env.CLAUDENOTCH_CONTROL_JSON) return { ...DEFAULT_CONTROL, ...JSON.parse(process.env.CLAUDENOTCH_CONTROL_JSON) };
    const s = JSON.parse(fs.readFileSync(settingsFile(), 'utf8'));
    if (s.control) return { ...DEFAULT_CONTROL, ...s.control };
  } catch { /* defaults */ }
  return DEFAULT_CONTROL;
}

// ---------- the agent ----------
const state = { messages: [], sessionId: null, running: false, island: 'hidden', step: '', canContinue: false };
let child = null;
let generation = 0;
let hideTimer = null;

function load() {
  try {
    const d = JSON.parse(fs.readFileSync(convoFile(), 'utf8'));
    state.messages = d.messages || []; state.sessionId = d.sessionId || null; state.canContinue = !!state.sessionId;
  } catch { /* first run */ }
}
function save() {
  try { fs.mkdirSync(dataDir(), { recursive: true }); fs.writeFileSync(convoFile(), JSON.stringify({ messages: state.messages, sessionId: state.sessionId })); } catch { /* ignore */ }
}
function broadcast() {
  const snap = { ...state };
  for (const w of [island, chat]) if (w && !w.isDestroyed()) w.webContents.send('state', snap);
}
function setIsland(mode) {
  state.island = mode; clearTimeout(hideTimer);
  // While Claude works, the island must never hold keyboard focus (it would steal Claude's keystrokes).
  if (island && !island.isDestroyed()) { island.setFocusable(mode !== 'running' && mode !== 'done'); if (mode === 'running') island.blur(); }
  if (mode === 'done') hideTimer = setTimeout(() => { if (state.island === 'done') setIsland('hidden'); }, 8000);
  placeIsland(); broadcast();
}

/** Find claude: the native installer's .exe, else the npm install's cli.js run through Electron's own Node. */
function resolveClaude() {
  const home = os.homedir();
  const exe = process.platform === 'win32' ? 'claude.exe' : 'claude';
  const candidates = [path.join(home, '.local', 'bin', exe), path.join(home, '.claude', 'local', exe),
    '/opt/homebrew/bin/claude', '/usr/local/bin/claude'];
  for (const c of candidates) if (fs.existsSync(c)) return { cmd: c, prefix: [], env: {} };
  const where = spawnSync(process.platform === 'win32' ? 'where' : 'which', ['claude'], { encoding: 'utf8' });
  for (const line of (where.stdout || '').split(/\r?\n/).filter(Boolean)) {
    if (/\.exe$/i.test(line) || process.platform !== 'win32') return { cmd: line, prefix: [], env: {} };
    const cli = path.join(path.dirname(line), 'node_modules', '@anthropic-ai', 'claude-code', 'cli.js');
    if (fs.existsSync(cli)) return { cmd: process.execPath, prefix: [cli], env: { ELECTRON_RUN_AS_NODE: '1' } };
  }
  return null;
}

/** GUI apps often start with a shorter PATH than a terminal (new installs are missed). Add the usual tool folders. */
function extraDirs() {
  const home = os.homedir(), local = process.env.LOCALAPPDATA || path.join(home, 'AppData', 'Local');
  return [path.join(home, '.local', 'bin'), path.join(home, '.cargo', 'bin'), path.join(local, 'Microsoft', 'WinGet', 'Links'),
    path.join(local, 'Programs', 'uv'), ...findWingetToolDirs(local, fs, path.join), '/opt/homebrew/bin', '/usr/local/bin'];
}
function pathKey(env) { return Object.keys(env).find((k) => k.toLowerCase() === 'path') || 'PATH'; }
function withExtendedPath(env) {
  const k = pathKey(env), sep = process.platform === 'win32' ? ';' : ':';
  const have = (env[k] || '').split(sep);
  env[k] = [...have, ...extraDirs().filter((d) => !have.includes(d))].filter(Boolean).join(sep);
  return env;
}
function onPath(cmd, env) {
  if (path.isAbsolute(cmd)) return fs.existsSync(cmd);
  const exts = process.platform === 'win32' ? ['', '.exe', '.cmd', '.bat'] : [''];
  return (env[pathKey(env)] || '').split(process.platform === 'win32' ? ';' : ':').some((d) => d && exts.some((e) => fs.existsSync(path.join(d, cmd + e))));
}

function addAssistant(text, outcome) { state.messages.push({ role: 'assistant', text, outcome, at: Date.now() }); }

function send(text, continuing = true) {
  const task = String(text || '').trim();
  if (!task || state.running) return;
  if (!continuing || !state.sessionId) { state.sessionId = null; state.messages = []; }
  state.messages.push({ role: 'user', text: task, at: Date.now() });
  const claude = resolveClaude();
  if (!claude) {
    addAssistant("I can't find Claude Code. Install it from https://claude.com/claude-code, sign in once, then try again.", 'incomplete');
    state.canContinue = !!state.sessionId; save(); setIsland('attention'); return;
  }
  const env = withExtendedPath({ ...process.env, ...claude.env });
  const control = loadControl();
  if (!onPath(control.command, env)) {
    addAssistant(friendlyError('failed to connect', control), 'incomplete');
    state.canContinue = !!state.sessionId; save(); setIsland('attention'); return;
  }
  // Get out of the way: a focused chat or island window would swallow the first keys Claude sends to your app.
  if (chat && !chat.isDestroyed() && chat.isFocused()) chat.minimize();
  state.running = true; state.step = 'Starting…'; save(); setIsland('running');
  const gen = ++generation;
  for (const k of Object.keys(env)) if (k.startsWith('CLAUDE_CODE_') || ['CLAUDECODE', 'CLAUDE_PID', 'CLAUDE_EFFORT'].includes(k)) delete env[k];
  let buf = '', finished = false;
  const finish = (text, outcome, sessionId) => {
    if (gen !== generation || finished) return;
    finished = true; child = null; state.running = false; state.step = '';
    if (sessionId) state.sessionId = sessionId;
    state.canContinue = !!state.sessionId;
    const friendly = outcome !== 'done' ? friendlyError(text, control) : null;
    addAssistant(friendly || text || 'Claude finished without an answer.', text ? outcome : 'incomplete');
    save();
    const mode = text && outcome === 'done' ? 'done' : 'attention';
    setIsland(mode);
    if (mode === 'attention' && Notification.isSupported()) new Notification({ title: outcome === 'needs_input' ? 'Claude needs you' : 'Claude did not finish', body: (text || '').slice(0, 140) }).show();
  };
  try {
    child = spawn(claude.cmd, [...claude.prefix, ...buildArgs({ task, sessionId: state.sessionId, control })],
      { env, cwd: os.homedir(), stdio: ['ignore', 'pipe', 'ignore'], windowsHide: true });
  } catch (e) { return finish(`Could not start Claude: ${e.message}`, 'incomplete'); }
  child.on('error', (e) => finish(`Could not start Claude: ${e.message}`, 'incomplete'));
  child.stdout.on('data', (d) => {
    buf += d.toString('utf8'); let i;
    while ((i = buf.indexOf('\n')) !== -1) {
      const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
      const ev = line && parseLine(line);
      if (!ev || gen !== generation) continue;
      if (ev.kind === 'step') { state.step = ev.text; broadcast(); }
      else if (ev.kind === 'result') finish(ev.text, ev.outcome, ev.sessionId);
      else if (ev.kind === 'error') finish(ev.text, 'incomplete', ev.sessionId);
    }
  });
  // Exiting with no answer is never "done".
  child.on('close', (code) => finish('', 'incomplete'));
}
function killTree(p) {
  if (!p) return;
  if (process.platform === 'win32') spawnSync('taskkill', ['/pid', String(p.pid), '/T', '/F'], { windowsHide: true });
  else try { p.kill('SIGTERM'); } catch { /* gone */ }
}
function stop() {
  if (!child) return;
  const p = child; generation++; child = null; killTree(p);
  state.running = false; state.step = '';
  addAssistant('Stopped.', 'incomplete'); state.canContinue = !!state.sessionId; save(); setIsland('attention');
}

// ---------- windows ----------
let island = null, chat = null, tray = null;
const ISLAND_W = 520;
let islandH = 150;

function placeIsland() {
  if (!island || island.isDestroyed()) return;
  if (state.island === 'hidden') { island.hide(); return; }
  const wa = screen.getPrimaryDisplay().bounds;
  island.setBounds({ x: Math.round(wa.x + wa.width / 2 - ISLAND_W / 2), y: wa.y, width: ISLAND_W, height: islandH });
  if (!island.isVisible()) island.showInactive();
  if (state.island === 'input' || state.island === 'attention') { island.show(); island.focus(); }
}
function createIsland() {
  island = new BrowserWindow({
    width: ISLAND_W, height: islandH, frame: false, transparent: true, resizable: false, movable: false, hasShadow: false,
    alwaysOnTop: true, skipTaskbar: true, show: false, focusable: true, fullscreenable: false,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true },
  });
  island.setAlwaysOnTop(true, 'screen-saver');
  island.loadFile(path.join(__dirname, 'island.html'));
}
function showChat() {
  if (!chat || chat.isDestroyed()) {
    chat = new BrowserWindow({
      width: 480, height: 640, minWidth: 380, minHeight: 440, title: 'Claude Notch', backgroundColor: '#14141a', autoHideMenuBar: true,
      webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true },
    });
    chat.loadFile(path.join(__dirname, 'chat.html'));
    chat.on('closed', () => { chat = null; });
  }
  chat.show(); chat.focus();
}
function toggleInput() {
  if (state.running) { setIsland('running'); return; }
  setIsland(state.island === 'input' ? 'hidden' : 'input');
}

// ---------- ipc ----------
ipcMain.handle('get-state', () => ({ ...state }));
ipcMain.on('send', (_e, text) => send(text, true));
ipcMain.on('stop', stop);
ipcMain.on('dismiss', () => { if (!state.running) setIsland('hidden'); });
ipcMain.on('new-chat', () => { if (state.running) return; state.messages = []; state.sessionId = null; state.canContinue = false; save(); broadcast(); });
ipcMain.on('open-chat', showChat);
ipcMain.on('island-resize', (_e, h) => { islandH = Math.max(60, Math.min(400, Math.round(h))); placeIsland(); });

// ---------- app ----------
app.on('second-instance', toggleInput);
app.whenReady().then(() => {
  load(); createIsland();
  tray = new Tray(nativeImage.createFromPath(path.join(__dirname, '..', 'assets', 'tray.png')));
  tray.setToolTip('Claude Notch');
  const buildMenu = () => Menu.buildFromTemplate([
    { label: 'Ask Claude…  (Ctrl+Alt+S)', click: toggleInput },
    { label: 'Open Chat  (Ctrl+Alt+C)', click: showChat },
    { type: 'separator' },
    { label: 'Launch at Login', type: 'checkbox', checked: app.getLoginItemSettings().openAtLogin,
      click: (i) => app.setLoginItemSettings({ openAtLogin: i.checked }) },
    { label: 'Settings file…', click: () => { try { if (!fs.existsSync(settingsFile())) { fs.mkdirSync(dataDir(), { recursive: true }); fs.writeFileSync(settingsFile(), JSON.stringify({ control: DEFAULT_CONTROL }, null, 2)); } } catch {} shell.openPath(settingsFile()); } },
    { type: 'separator' },
    { label: 'Quit Claude Notch', click: () => app.quit() },
  ]);
  tray.setContextMenu(buildMenu()); tray.on('click', toggleInput); tray.on('right-click', () => tray.setContextMenu(buildMenu()));
  if (!globalShortcut.register('Control+Alt+S', toggleInput)) console.error('Ctrl+Alt+S is taken by another app');
  if (!globalShortcut.register('Control+Alt+C', showChat)) console.error('Ctrl+Alt+C is taken by another app');
  if (app.isPackaged && !app.getLoginItemSettings().openAtLogin && !fs.existsSync(path.join(dataDir(), '.login-asked'))) {
    app.setLoginItemSettings({ openAtLogin: true }); try { fs.writeFileSync(path.join(dataDir(), '.login-asked'), '1'); } catch {}
  }
  if (process.env.CLAUDENOTCH_SHOW) setIsland(process.env.CLAUDENOTCH_SHOW);
  if (process.env.CLAUDENOTCH_AUTOSEND) setTimeout(() => send(process.env.CLAUDENOTCH_AUTOSEND, false), 800); // test hook
  if (process.env.CLAUDENOTCH_SHOWCHAT) showChat();
});
app.on('will-quit', () => { globalShortcut.unregisterAll(); killTree(child); });
app.on('window-all-closed', () => { /* stay in the tray */ });
