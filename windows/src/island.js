const pill = document.getElementById('pill'), wrap = document.getElementById('wrap');
let last = '', draft = '';
const report = () => api.resize(wrap.getBoundingClientRect().height);
function render(s) {
  document.body.className = s.island;
  const key = s.island + '|' + s.step + '|' + s.messages.length;
  if (key === last) return; last = key;
  const lastMsg = [...s.messages].reverse().find((m) => m.role === 'assistant');
  if (s.island === 'input') {
    pill.innerHTML = `<div class="row"><input id="box" placeholder="${s.canContinue ? 'Reply to Claude…' : 'Ask Claude to do something…'}" autofocus><button class="go" id="go">Send</button></div>
      <div class="hint">Enter to send · Esc to close${s.canContinue ? ' · continues your last chat' : ''}</div>`;
    const box = document.getElementById('box'); box.value = draft; box.focus();
    box.oninput = () => (draft = box.value);
    const go = () => { const t = box.value.trim(); if (t) { draft = ''; api.send(t); } };
    box.onkeydown = (e) => { if (e.key === 'Enter') go(); if (e.key === 'Escape') api.dismiss(); };
    document.getElementById('go').onclick = go;
  } else if (s.island === 'running') {
    pill.innerHTML = `<div class="row"><div class="dots"><i></i><i></i><i></i></div><div class="step">${esc(s.step || 'Working…')}</div><button id="chat">Chat</button><button class="stop" id="stop">Stop</button></div>`;
    document.getElementById('stop').onclick = api.stop; document.getElementById('chat').onclick = api.openChat;
  } else if (s.island === 'attention' || s.island === 'done') {
    const [label, cls] = badge(lastMsg?.outcome) || ['Done', 'ok'];
    pill.innerHTML = `<div class="row"><span class="tag ${cls}">${label}</span><span style="flex:1"></span><button id="chat">Open chat</button><button id="x">${s.island === 'done' ? 'Close' : 'Dismiss'}</button></div>
      <div class="msg">${md(lastMsg?.text || '')}</div>
      ${s.island === 'attention' ? `<div class="row"><input id="box" placeholder="Reply…"><button class="go" id="go">Send</button></div>` : ''}`;
    document.getElementById('x').onclick = api.dismiss; document.getElementById('chat').onclick = api.openChat;
    const box = document.getElementById('box');
    if (box) { box.focus(); const go = () => { const t = box.value.trim(); if (t) api.send(t); }; box.onkeydown = (e) => { if (e.key === 'Enter') go(); if (e.key === 'Escape') api.dismiss(); }; document.getElementById('go').onclick = go; }
  }
  requestAnimationFrame(report);
}
api.onState(render); api.getState().then(render);
new ResizeObserver(report).observe(wrap);
