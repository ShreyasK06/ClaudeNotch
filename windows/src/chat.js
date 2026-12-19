const list = document.getElementById('list'), box = document.getElementById('box'), sendBtn = document.getElementById('send');
let st = { messages: [], running: false, canContinue: false, step: '' };
const SUGGEST = ['Open Notepad and start a new note', 'Show me what is on my calendar today', 'Turn on Do Not Disturb'];
function render(s) {
  st = s;
  box.placeholder = s.canContinue ? 'Follow up…' : 'Ask Claude to do something…';
  sendBtn.disabled = s.running;
  const stick = list.scrollHeight - list.scrollTop - list.clientHeight < 80;
  if (!s.messages.length && !s.running) {
    list.innerHTML = `<div class="empty"><div class="logo" style="width:44px;height:44px;margin:auto;border-radius:14px;background:linear-gradient(135deg,#a78bfa,#2e1065)"></div><h2>What should Claude do?</h2><div>It uses your PC like you would. Follow up any time.</div><div class="chips">${SUGGEST.map((t) => `<button class="chip">${esc(t)}</button>`).join('')}</div></div>`;
    list.querySelectorAll('.chip').forEach((c) => (c.onclick = () => { box.value = c.textContent; box.focus(); }));
    return;
  }
  list.innerHTML = s.messages.map((m) => {
    if (m.role === 'user') return `<div class="u">${md(m.text)}</div>`;
    const [label, cls] = badge(m.outcome) || ['', ''];
    const t = new Date(m.at || Date.now()).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
    return `<div class="a"><div class="meta">${label ? `<span class="pillb ${cls}">${label}</span>` : ''}<span>${t}</span></div>${md(m.text)}</div>`;
  }).join('') + (s.running ? `<div class="live"><i></i>${esc(s.step || 'Working…')}</div>` : '');
  if (stick) list.scrollTop = list.scrollHeight;
}
const send = () => { const t = box.value.trim(); if (!t || st.running) return; box.value = ''; fit(); api.send(t); };
const fit = () => { box.style.height = 'auto'; box.style.height = Math.min(box.scrollHeight, 140) + 'px'; };
box.oninput = fit; box.onkeydown = (e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); send(); } };
sendBtn.onclick = send; document.getElementById('new').onclick = api.newChat;
api.onState(render); api.getState().then((s) => { render(s); box.focus(); });
