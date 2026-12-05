'use strict';

const $ = id => document.getElementById(id);
const { core, extensions, guides, tests } = JSON.parse($('site-data').textContent);
const key = 'cse487-lab-guide-v1';
const defaults = () => ({ completed: {}, checks: {}, tests: {}, selected: {}, theme: 'dark', setup: { hypervisor: 'virtualbox', mint: '22', size: '3' } });
let state = defaults();
try {
  const saved = JSON.parse(localStorage.getItem(key));
  if (saved && typeof saved === 'object') {
    state = { ...state, ...saved, setup: { ...state.setup, ...saved.setup } };
  }
} catch { /* The site still works when browser storage is unavailable. */ }

function save() {
  try { localStorage.setItem(key, JSON.stringify(state)); }
  catch { notify('Changes are available for this session only.'); }
}

function el(tag, cls, text) {
  const node = document.createElement(tag);
  if (cls) node.className = cls;
  if (text != null) node.textContent = text;
  return node;
}

function link(text, href, cls) {
  const node = el('a', cls, text);
  node.href = href;
  return node;
}

const guidePath = (id, anchor) => `#guide/${id}${anchor ? '/' + encodeURIComponent(anchor) : ''}`;
const stage = (id) => core.find(([slug]) => slug === id);
const extension = (id) => extensions.find(([slug]) => slug === id);
let activeDoc = '';
let currentView = 'home';
let toastTimer;

function notify(message) {
  $('toast').textContent = message;
  $('toast').hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $('toast').hidden = true; }, 2300);
}

function stageCard([id, name, description]) {
  const item = link(null, guidePath(id), 'stage-card');
  const number = el('span', 'stage-number', state.completed[id] ? '✓' : id.slice(0, 2).toUpperCase());
  number.setAttribute('aria-label', state.completed[id] ? 'Completed' : id.slice(0, 2));
  const copy = el('span');
  copy.append(el('strong', '', name), el('small', '', description));
  const arrow = el('span', 'stage-arrow', '→');
  arrow.setAttribute('aria-hidden', 'true');
  item.append(number, copy, arrow);
  return item;
}

function updateProgress() {
  const done = core.filter(([id]) => state.completed[id]).length;
  $('core-progress').value = done;
  $('progress-summary').textContent = `${done} of ${core.length} stages verified`;
  const next = core.find(([id]) => !state.completed[id]);
  $('start-link').href = next ? guidePath(next[0]) : '#tests';
  $('start-link').firstChild.textContent = done === 0 ? 'Start the build ' : next ? 'Resume the build ' : 'Review test evidence ';
  $('roadmap').replaceChildren(...core.map(stageCard));
  for (const [id] of core) {
    const mark = $(`nav-${id}`).querySelector('.nav-mark');
    mark.textContent = state.completed[id] ? '✓' : id.slice(0, 2);
  }
  renderExtensionSummary();
}

for (const [id, name] of core) {
  const entry = link(null, guidePath(id), 'nav-link');
  entry.id = `nav-${id}`;
  const mark = el('span', 'nav-mark', id.slice(0, 2));
  mark.setAttribute('aria-hidden', 'true');
  entry.append(mark, document.createTextNode(name));
  $('core-nav').append(entry);
}

const hypervisors = {
  virtualbox: ['VirtualBox', 'On both VMs, select Internal Network and use the same name (for example, track2-lab). Tick Cable Connected.'],
  vmware: ['VMware', 'Attach both VMs to the same LAN Segment, or use a host-only network with forwarding disabled.'],
  kvm: ['KVM / virt-manager', 'Choose the same isolated virtual network on both guests. Check that it does not forward traffic and is not the default NAT network.'],
};

function extensionTarget() { return Number(state.setup.size) - 2; }

function renderSetup() {
  const [name, advice] = hypervisors[state.setup.hypervisor] || hypervisors.virtualbox;
  const compatible = state.setup.mint === '22';
  const result = $('setup-result');
  result.replaceChildren(el('h2', '', `${name} setup`), el('p', '', advice), el('p', '', compatible
    ? 'Mint 22.x is the reference. Complete the package and container checks before removing NAT.'
    : 'The commands target Mint 22.x. Verify package availability, Podman networking and OpenSSL capabilities on your release before continuing.'));
  const target = extensionTarget();
  result.append(el('p', '', `Excellent-band target for ${state.setup.size} students: ${target} ${target === 1 ? 'extension' : 'extensions'}.`));
  const actions = el('div', 'actions');
  actions.append(link('Go to network setup →', guidePath('01-mint-network'), 'button primary'),
    link('Pick extensions', '#extensions', 'button secondary'));
  result.append(actions);
}

function renderExtensionSummary() {
  const selected = extensions.filter(([id]) => state.selected[id]);
  const complete = selected.filter(([id]) => state.completed[id]).length;
  $('extension-summary').textContent = `For ${state.setup.size} students, complete ${extensionTarget()} for the Excellent band. ${selected.length} selected · ${complete} of ${extensionTarget()} verified.`;
}

function renderExtensions() {
  renderExtensionSummary();
  $('extension-cards').replaceChildren(...extensions.map(item => {
    const [id, name] = item;
    const panel = el('div', 'extension-card');
    const label = el('label', '', 'Include in my plan');
    const check = el('input');
    check.type = 'checkbox';
    check.checked = Boolean(state.selected[id]);
    check.setAttribute('aria-label', `Include ${name} in my plan`);
    check.addEventListener('change', () => {
      state.selected[id] = check.checked;
      save();
      renderExtensionSummary();
    });
    label.prepend(check);
    panel.append(stageCard(item), label);
    return panel;
  }));
}

const formFields = { hypervisor: 'hypervisor', mint: 'mint', size: 'group-size' };
for (const [field, id] of Object.entries(formFields)) {
  const input = $(id);
  if (Array.from(input.options).some(option => option.value === state.setup[field])) input.value = state.setup[field];
  else state.setup[field] = input.value;
  input.addEventListener('change', () => {
    state.setup[field] = input.value;
    save();
    renderSetup();
  });
}
$('setup-form').addEventListener('submit', event => event.preventDefault());

function testGuide(id) {
  if (['TC-04', 'TC-05'].includes(id)) return '02-ca';
  if (['TC-01', 'TC-03', 'TC-09', 'TC-10', 'TC-21', 'TC-24'].includes(id)) return '03-https';
  if (['TC-08', 'TC-17', 'TC-18', 'TC-20', 'TC-22'].includes(id)) return '05-lifecycle';
  if (['TC-11', 'TC-12', 'TC-19', 'TC-23', 'TC-27'].includes(id)) return '06-pdf';
  return id === 'TC-13' ? '07-deliver' : '04-mtls';
}

const statuses = { pending: 'Not run', pass: 'Passed', fail: 'Needs rerun' };
function updateTests() {
  const filter = $('test-filter').value;
  let passed = 0, failed = 0, shown = 0;
  for (const [id] of tests) {
    const status = state.tests[id]?.status || 'pending';
    passed += Number(status === 'pass');
    failed += Number(status === 'fail');
    const visible = filter === 'all' || status === filter;
    $(`test-${id}`).hidden = !visible;
    shown += Number(visible);
  }
  $('test-summary').textContent = `${passed} / ${tests.length} passed · ${failed} need a rerun · ${shown} shown`;
}

for (const [id, title, expected] of tests) {
  const panel = el('article', 'panel test-case');
  panel.id = `test-${id}`;
  const info = el('div');
  const heading = el('h2');
  const code = el('code', '', id);
  heading.append(code, document.createTextNode(` ${title}`));
  info.append(heading, el('p', '', expected), link('Open test instructions →', guidePath(testGuide(id)), 'test-link'));
  const controls = el('div', 'test-controls');
  const statusLabel = el('label', '', 'Status');
  const select = el('select');
  select.setAttribute('aria-label', `Status for ${id}`);
  for (const [value, label] of Object.entries(statuses)) {
    select.add(new Option(label, value));
  }
  select.value = state.tests[id]?.status || 'pending';
  const evidenceLabel = el('label', '', 'Evidence ID');
  const evidence = el('input');
  evidence.type = 'text'; evidence.placeholder = 'E-01'; evidence.maxLength = 32;
  evidence.value = state.tests[id]?.evidence || '';
  evidence.setAttribute('aria-label', `Evidence ID for ${id}`);
  function update() {
    state.tests[id] = { status: select.value, evidence: evidence.value.trim() };
    save();
    updateTests();
  }
  select.addEventListener('change', update);
  evidence.addEventListener('input', update);
  statusLabel.append(select); evidenceLabel.append(evidence);
  controls.append(statusLabel, evidenceLabel);
  panel.append(info, controls);
  $('test-cases').append(panel);
}
$('test-filter').addEventListener('change', updateTests);

function download(name, blob) {
  const url = URL.createObjectURL(blob);
  const anchor = el('a');
  anchor.href = url; anchor.download = name;
  document.body.append(anchor);
  anchor.click();
  anchor.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10000);
}

function csvValue(raw) {
  let value = String(raw);
  if (/^[\s\uFEFF]*[=+@\-]/.test(value) || /^[\t\r\n]/.test(value)) value = "'" + value;
  return `"${value.replace(/"/g, '""')}"`;
}

$('export-tests').addEventListener('click', () => {
  const rows = [['Test ID', 'Case', 'Expected result', 'Status', 'Evidence ID'], ...tests.map(([id, title, expected]) =>
    [id, title, expected, statuses[state.tests[id]?.status] || statuses.pending, state.tests[id]?.evidence || ''])];
  download('cse487-test-tracker.csv', new Blob([rows.map(row => row.map(csvValue).join(',')).join('\r\n') + '\r\n'], { type: 'text/csv;charset=utf-8' }));
});

$('download-kit').addEventListener('click', () => {
  const bytes = Uint8Array.from(atob($('kit-data').textContent.trim()), c => c.charCodeAt(0));
  download('cse487-lab-kit.zip', new Blob([bytes], { type: 'application/zip' }));
});

function setTheme(theme) {
  document.documentElement.dataset.theme = theme;
  $('theme').textContent = theme === 'light' ? '☾' : '☼';
  $('theme').setAttribute('aria-label', `Switch to ${theme === 'light' ? 'dark' : 'light'} theme`);
}
setTheme(state.theme);
$('theme').addEventListener('click', () => {
  state.theme = state.theme === 'light' ? 'dark' : 'light';
  setTheme(state.theme);
  save();
});

for (const input of document.querySelectorAll('[data-check]')) {
  input.dataset.default = String(input.checked);
  if (Object.hasOwn(state.checks, input.dataset.check)) input.checked = state.checks[input.dataset.check];
  input.addEventListener('change', () => {
    state.checks[input.dataset.check] = input.checked;
    save();
  });
}

$('reset-progress').addEventListener('click', () => {
  if (!window.confirm('Clear the saved stage and in-guide checklists in this browser? Your setup, extension selection and test tracker will be kept.')) return;
  state.completed = {};
  state.checks = {};
  for (const input of document.querySelectorAll('[data-check]')) input.checked = input.dataset.default === 'true';
  save();
  updateProgress();
  notify('Checklist progress reset.');
});

for (const table of document.querySelectorAll('.guide table')) {
  const wrapper = el('div', 'table-scroll');
  wrapper.tabIndex = 0;
  wrapper.setAttribute('role', 'region');
  wrapper.setAttribute('aria-label', 'Guide table');
  table.replaceWith(wrapper); wrapper.append(table);
}

document.addEventListener('click', async event => {
  const button = event.target.closest('.copy');
  if (!button) return;
  const code = button.closest('.code-block').querySelector('code');
  const text = code.textContent.replace(/\n$/, '');
  const selectCode = () => {
    const range = document.createRange();
    range.selectNodeContents(code);
    window.getSelection().removeAllRanges();
    window.getSelection().addRange(range);
  };
  try {
    if (!navigator.clipboard?.writeText) throw new Error('Clipboard unavailable');
    await navigator.clipboard.writeText(text);
  } catch {
    selectCode();
    let copied = false;
    try { copied = document.execCommand('copy'); } catch { /* Offer a manual copy. */ }
    if (!copied) {
      notify('Code selected. Use your browser’s Copy shortcut.');
      return;
    }
    window.getSelection().removeAllRanges();
  }
  button.textContent = 'Copied';
  clearTimeout(button.copyTimer);
  button.copyTimer = setTimeout(() => { button.textContent = 'Copy'; }, 1300);
  notify('Copied to clipboard.');
});

function updateCheckpoint() {
  const done = Boolean(state.completed[activeDoc]);
  $('complete-guide').textContent = done ? '✓ Checkpoint complete' : 'Mark checkpoint complete';
  $('complete-guide').setAttribute('aria-pressed', String(done));
}

$('complete-guide').addEventListener('click', () => {
  if (!stage(activeDoc) && !extension(activeDoc)) return;
  state.completed[activeDoc] = !state.completed[activeDoc];
  save();
  updateCheckpoint();
  updateProgress();
});

function renderGuide(id, anchor) {
  const data = guides[id];
  const coreStage = stage(id);
  const extra = extension(id);
  $('guide-heading').textContent = data.title;
  $('guide-kicker').textContent = coreStage ? `CORE BUILD / STAGE ${id.slice(0, 2)}` : extra ? `EXTENSION / ${id.slice(0, 2).toUpperCase()}` : 'LAB REFERENCE';
  $('guide-toolbar').hidden = !coreStage && !extra;
  if (coreStage || extra) updateCheckpoint();
  const jump = $('quick-jump');
  const outline = $('outline');
  jump.replaceChildren(); outline.replaceChildren(el('p', 'eyebrow', 'ON THIS PAGE'));
  const seen = new Set();
  for (const item of data.outline) {
    const entry = link(item.title, guidePath(id, item.id), item.level > 2 ? 'outline-sub' : '');
    if (item.id === anchor) entry.setAttribute('aria-current', 'location');
    outline.append(entry);
    const role = item.title.match(/^(?:\d+\. )?(Server|Client)(?:\s+(?:setup|implementation)|\s*[:—])/i)?.[1];
    if (role && !seen.has(role)) {
      jump.append(link(`${role} VM ↓`, guidePath(id, item.id), `role role-${role.toLowerCase()}`));
      seen.add(role);
    }
  }
  const checkpoint = data.outline.find(item => /save the stage|checkpoint/i.test(item.title));
  if (checkpoint) jump.append(link('Checkpoint ↓', guidePath(id, checkpoint.id), 'role'));
  const navigation = $('guide-pagination');
  navigation.replaceChildren();
  if (coreStage) {
    const idx = core.indexOf(coreStage);
    if (idx > 0) navigation.append(link(`← ${core[idx - 1][1]}`, guidePath(core[idx - 1][0]), 'button secondary'));
    navigation.append(idx < core.length - 1 ? link(`${core[idx + 1][1]} →`, guidePath(core[idx + 1][0]), 'button primary') : link('Choose extensions →', '#extensions', 'button primary'));
  } else {
    navigation.append(link(extra ? '← Extension picker' : '← Resources', extra ? '#extensions' : '#resources', 'button secondary'));
  }
}

function closeMenu() {
  $('sidebar').classList.remove('is-open');
  $('menu').setAttribute('aria-expanded', 'false');
}
$('menu').addEventListener('click', () => $('menu').setAttribute('aria-expanded', String($('sidebar').classList.toggle('is-open'))));

function route(initial = false) {
  if (location.hash === '#main-content') { $('main-content').focus(); return; }
  let [view = '', id = '', anchor = ''] = location.hash.slice(1).split('/');
  try { anchor = decodeURIComponent(anchor); } catch { anchor = ''; }
  if (view === 'guide' && !Object.hasOwn(guides, id)) view = 'home';
  if (!['home', 'setup', 'extensions', 'resources', 'tests', 'guide'].includes(view)) view = 'home';
  const sameDoc = currentView === 'guide' && activeDoc === id;
  currentView = view;
  for (const section of document.querySelectorAll('.view')) section.hidden = section.id !== `view-${view}`;
  if (activeDoc) $(`guide-${activeDoc}`).hidden = true;
  activeDoc = view === 'guide' ? id : '';
  if (activeDoc) {
    $(`guide-${id}`).hidden = false;
    renderGuide(id, anchor);
  } else if (view === 'setup') renderSetup();
  else if (view === 'extensions') renderExtensions();
  else if (view === 'tests') updateTests();
  const selectedNav = activeDoc ? (stage(id) ? guidePath(id) : extension(id) || id === '08-extensions' ? '#extensions' : '#resources') : `#${view}`;
  for (const nav of document.querySelectorAll('.nav-link')) {
    if (nav.getAttribute('href') === selectedNav) nav.setAttribute('aria-current', 'page');
    else nav.removeAttribute('aria-current');
  }
  const target = activeDoc && anchor && $(`${id}--${anchor}`);
  document.title = `${activeDoc ? guides[id].title : $(`${view}-heading`).textContent.replace(/\s+/g, ' ')} · CSE487 Lab Guide`;
  closeMenu();
  if (target) { target.focus({ preventScroll: true }); target.scrollIntoView(); }
  else if (initial || !sameDoc || !anchor) {
    window.scrollTo(0, 0);
    if (!initial) {
      const heading = $(`${view}-heading`);
      heading.tabIndex = -1;
      heading.focus({ preventScroll: true });
    }
  }
}
window.addEventListener('hashchange', () => route());
document.querySelector('.skip').addEventListener('click', event => { event.preventDefault(); $('main-content').focus(); });

const clean = text => text.trim().replace(/\s+/g, ' ');
let searchIndex;
function makeSearchIndex() {
  const results = [];
  for (const [id, meta] of Object.entries(guides)) {
    const article = $(`guide-${id}`);
    let entry = { id, anchor: '', title: meta.title, path: meta.title, text: '' };
    results.push(entry);
    for (const child of article.children) {
      if (/^H[2-6]$/.test(child.tagName)) {
        entry = { id, anchor: child.id.slice(id.length + 2), title: child.textContent, path: meta.title, text: '' };
        results.push(entry);
      } else entry.text += ` ${clean(child.textContent)}`;
    }
  }
  return results;
}

function search() {
  const q = clean($('search-input').value).toLowerCase();
  const container = $('search-results');
  if (!q) {
    container.replaceChildren(el('p', 'muted', 'Search stage titles, section content, commands, and test IDs.'));
    return;
  }
  searchIndex ||= makeSearchIndex();
  const terms = q.split(' ');
  const found = searchIndex.map(entry => {
    const title = entry.title.toLowerCase();
    const path = entry.path.toLowerCase();
    const text = entry.text.toLowerCase();
    if (!terms.every(t => `${title} ${path} ${text}`.includes(t))) return null;
    const score = terms.reduce((sum, term) => sum + (title.includes(term) ? 8 : path.includes(term) ? 3 : 1), 0) + (title.includes(q) ? 6 : 0);
    const pos = Math.max(0, terms.map(t => text.indexOf(t)).filter(n => n >= 0).sort((a,b) => a-b)[0] - 25 || 0);
    return { ...entry, score, snippet: (pos ? '…' : '') + entry.text.slice(pos, pos + 105).trim() + (entry.text.length > pos + 105 ? '…' : '') };
  }).filter(Boolean).sort((a, b) => b.score - a.score);
  container.replaceChildren(...found.slice(0, 12).map(result => {
    const item = link(null, guidePath(result.id, result.anchor), 'search-result');
    item.append(el('strong', '', result.title), el('small', '', result.anchor ? `${result.path} · ${result.snippet}` : result.snippet));
    item.addEventListener('click', () => $('search-dialog').close());
    return item;
  }));
  if (!found.length) container.append(el('p', 'muted', 'No matching guides. Try a stage name, tool, or test ID.'));
}

function openSearch() {
  if (!$('search-dialog').open) $('search-dialog').showModal();
  $('search-input').focus();
  $('search-input').select();
  search();
}
$('open-search').addEventListener('click', openSearch);
$('close-search').addEventListener('click', () => $('search-dialog').close());
$('search-input').addEventListener('input', search);
$('search-input').addEventListener('keydown', event => {
  const first = $('search-results').querySelector('a');
  if (event.key === 'Enter' && first) first.click();
  if (event.key === 'ArrowDown' && first) { event.preventDefault(); first.focus(); }
});
document.addEventListener('keydown', event => {
  if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') { event.preventDefault(); openSearch(); }
  if (event.key === 'Escape' && !$('search-dialog').open) closeMenu();
});

updateProgress();
route(true);
