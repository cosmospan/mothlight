// Executed in an isolated WKContentWorld. 'a' is a structured WebKit argument.
// A document owns its opaque references. A replacement node gets a new ID.
if (!a.doc) return {error:'No committed document'};
if (globalThis.__moth?.doc !== a.doc) globalThis.__moth = {
  doc:a.doc,
  ids: new WeakMap(), live: new Map(), next: 0, prev: null
};
const state = globalThis.__moth;
const clean = text => (text || '').replace(/\s+/g, ' ').trim().slice(0, 160);
const role = e => e.getAttribute('role') || ({
  A:'link', BUTTON:'button', TEXTAREA:'textbox', SELECT:'combobox', SUMMARY:'button',
  INPUT: ({checkbox:'checkbox', radio:'radio', submit:'button', button:'button', search:'searchbox'})[e.type] || 'textbox'
})[e.tagName] || (e.isContentEditable ? 'textbox' : 'heading');
const visible = e => !e.closest('[hidden],[inert],[aria-hidden=true]') &&
  e.getClientRects().length && getComputedStyle(e).visibility === 'visible';
const label = e => clean(e.getAttribute('aria-label') ||
  e.getAttribute('aria-labelledby')?.split(/\s+/).map(id=>document.getElementById(id)?.textContent).join(' ') ||
  e.labels?.[0]?.innerText || e.placeholder || e.innerText || e.alt ||
  e.querySelector('img')?.alt || (e.type === 'submit' ? e.value : '') || e.title || e.name);
const secret = e => e.matches('input[type=password],input[type=file],[autocomplete*="password"],[autocomplete^="cc-"],[autocomplete="one-time-code"]');
const printable = e => !secret(e) && visible(e);
const read = () => (document.body?.innerText || '').trim();
if (a.op === 'metrics') {
  const nav = performance.getEntriesByType('navigation')[0];
  const old = performance.timing;
  const t = nav || old;
  if (!t) return {error:'Navigation timing unavailable'};
  const start = nav ? 0 : old.navigationStart;
  const span = (end, begin) => end && end >= begin ? Math.round((end-begin)*100)/100 : null;
  return {
    dnsMs:span(t.domainLookupEnd,t.domainLookupStart),
    connectMs:span(t.connectEnd,t.connectStart),
    responseStartMs:span(t.responseStart,start),
    domReadyMs:span(t.domContentLoadedEventEnd,start),
    loadMs:span(t.loadEventEnd,start),
    resources:performance.getEntriesByType('resource').length,
    elementCount:document.getElementsByTagName('*').length,
    viewport:[innerWidth,innerHeight]
  };
}
if (a.op === 'read') return {text:read().slice(0, a.limit*100)};
if (a.op === 'wait') return {found:read().includes(a.text)};
if (a.op === 'scroll') {
  window.scrollBy({top:Math.min(5000, Math.max(-5000, a.y ?? 650)),behavior:'instant'});
  return {y:window.scrollY};
}
if (a.op === 'snapshot' || a.op === 'find') {
  const query = (a.text || '').toLowerCase();
  const target = 'a[href],button,input:not([type=hidden]),select,textarea,summary,[role=button],[role=link],[role=tab],[role=menuitem],[contenteditable=true],h1,h2,h3';
  const nodes = [], live = new Map();
  let more = false, skipped = 0, scanned = 0;
  for (const e of document.querySelectorAll(target)) {
    if (++scanned > 10000) { more = true; break; }
    if (!printable(e)) continue;
    const name = label(e), type = role(e);
    if (query && !(type+' '+name).toLowerCase().includes(query)) continue;
    if (skipped++ < a.offset) continue;
    if (nodes.length >= a.limit) { more = true; break; }
    if (!state.ids.has(e)) state.ids.set(e,state.doc+'-'+(++state.next).toString(36));
    const ref = state.ids.get(e);
    const node = {ref,role:type,name};
    if (e.matches(':disabled,[aria-disabled=true]')) node.disabled = true;
    if (type==='checkbox'||type==='radio') node.checked = e.checked;
    if (e.hasAttribute('aria-expanded')) node.expanded = e.getAttribute('aria-expanded') === 'true';
    if (type==='link' && e.href) node.href = e.href.slice(0,240);
    nodes.push(node);
    live.set(ref,{e,name,type,href:e.href});
  }
  state.live = live;
  const key = JSON.stringify([query,a.limit,a.offset]);
  const prev = state.prev;
  state.prev = {key, values:new Map(nodes.map(n=>[n.ref,JSON.stringify(n)]))};
  const meta = {url:location.href.slice(0,1024),title:document.title.slice(0,160),more};
  if (a.diff && prev?.key === key) return {...meta,
    changed:nodes.filter(n=>prev.values.get(n.ref)!==JSON.stringify(n)),
    removed:[...prev.values.keys()].filter(ref=>!live.has(ref))};
  return {...meta,nodes};
}
const entry = state.live.get(a.ref), e = entry?.e;
if (!e || !e.isConnected || !printable(e) || label(e)!==entry.name ||
    role(e)!==entry.type || entry.href!==e.href) return {error:'Stale reference. Request a fresh snapshot.'};
if (e.matches(':disabled,[aria-disabled=true]')) return {error:'Disabled element'};
e.scrollIntoView({block:'center',behavior:'instant'});
if (a.op === 'click') {
  const r = e.getBoundingClientRect();
  const top = document.elementFromPoint(r.x+r.width/2,r.y+r.height/2);
  if (!top || !e.contains(top)) return {error:'Element is covered or outside the viewport'};
  e.click();
} else if (a.op === 'fill') {
  if (e.readOnly || !e.matches('input:not([type]),input[type=text],input[type=search],input[type=email],input[type=number],input[type=url],input[type=tel],textarea,select,[contenteditable=true]'))
    return {error:'Expected an editable text field or select'};
  e.focus();
  if (e.isContentEditable) e.textContent = a.text;
  else {
    const proto = e.tagName==='TEXTAREA' ? HTMLTextAreaElement.prototype :
      e.tagName==='SELECT' ? HTMLSelectElement.prototype : HTMLInputElement.prototype;
    Object.getOwnPropertyDescriptor(proto,'value').set.call(e,a.text);
  }
  e.dispatchEvent(new Event('input',{bubbles:true}));
  e.dispatchEvent(new Event('change',{bubbles:true}));
} else return {error:'Unsupported command'};
return {done:true};
