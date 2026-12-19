// Tiny helpers shared by both windows.
window.esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
// Safe mini-markdown: escape first, then bold / italic / code / line breaks.
window.md = (s) => esc(s).replace(/`([^`]+)`/g, '<code>$1</code>').replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>')
  .replace(/(^|[\s(])\*([^*\n]+)\*/g, '$1<i>$2</i>').replace(/\n/g, '<br>');
window.badge = (o) => ({ done: ['Done', 'ok'], needs_input: ['Needs your input', 'warn'], incomplete: ['Did not finish', 'bad'] }[o]);
