import { contextPacket, kinds, records } from './archive.mjs';
import { PreviewState, conversationMessages } from './preview-state.mjs';

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const searchInput = $('#archive-search'), resultsElement = $('#archive-results');
const detailElement = $('#source-detail'), copyButton = $('#copy-context'), copyStatus = $('#copy-status');
const sourceFilter = $('#source-filter'), resultPanel = $('#result-panel'), frame = $('#app-preview');
const state = new PreviewState(), quick = new PreviewState();
const quickPanel = $('#quick-panel'), quickInput = $('#quick-search');
let copyRequest = 0, quickFocused = false, readerFindOpen = false, readerFind = '', lastRecord = null;
const roles = new Set(['You', 'Agent', 'Tool']);
const dateFormatter = new Intl.DateTimeFormat('en', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
const conversationCount = records.filter(record => record.kind === 'conversation').length;
const contextCount = new Set(records.filter(record => record.kind !== 'conversation').map(record => record.location.split(' · ')[0])).size;

function element(tag, className = '', text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}
function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('class', 'ui-icon'); svg.setAttribute('aria-hidden', 'true');
  const use = document.createElementNS(svg.namespaceURI, 'use'); use.setAttribute('href', `#ui-${name}`); svg.append(use);
  return svg;
}
function button(text, action, className = 'native-button') {
  const node = element('button', className, text); node.type = 'button'; node.addEventListener('click', action); return node;
}
function kindLabel(record) {
  const label = element('span', 'record-kind', kinds[record.kind]); label.dataset.kind = record.kind;
  label.prepend(icon(record.kind === 'conversation' ? 'chat' : record.kind === 'instruction' ? 'rule' : 'book'));
  return label;
}
function showDialog(id) {
  for (const dialog of $$('dialog[open]')) dialog.close();
  $(`#${id}`).showModal();
}
function localAction(mode) {
  $('#local-action-heading').textContent = mode === 'notes' ? 'Add notes' : 'Add a project';
  $('#local-action-description').textContent = mode === 'notes'
    ? 'In the Mac app, choose a notes folder to index its Markdown and text files. The original files stay unchanged.'
    : 'In the Mac app, choose a project folder to include its memories, AGENTS.md, CLAUDE.md, and Cursor rules. The original files stay unchanged.';
  showDialog('local-action-dialog');
}
function revealSource() {
  if (!state.selection) return;
  $('#local-action-heading').textContent = 'Original source';
  $('#local-action-description').textContent = `${state.selection.location}\n\nThis is an example location. Reveal file opens the original file in Finder in the Mac app.`;
  showDialog('local-action-dialog');
}
async function copySelected() {
  const record = state.selection;
  if (!record || record.metadataOnly) return;
  const requested = ++copyRequest;
  try {
    if (!navigator.clipboard?.writeText) throw new Error('Clipboard unavailable');
    await navigator.clipboard.writeText(contextPacket(record));
    if (requested === copyRequest) copyStatus.textContent = 'Copied with source';
  } catch { if (requested === copyRequest) copyStatus.textContent = 'Copy is unavailable. Select the passage text instead.'; }
}
function resultCard(record) {
  const node = button('', () => selectRecord(record.id), `result-card${state.selected === record.id ? ' is-selected' : ''}`);
  node.dataset.recordId = record.id; node.setAttribute('aria-pressed', String(state.selected === record.id));
  const top = element('span', 'result-card-top'), date = element('time', 'record-date', dateFormatter.format(new Date(record.date)));
  date.dateTime = record.date; top.append(kindLabel(record), date);
  if (record.metadataOnly) top.append(element('span', 'metadata-tag', 'Title only'));
  node.append(top, element('h3', '', record.title), element('p', 'result-excerpt', record.excerpt), element('span', 'record-source', record.source));
  return node;
}
function selectRecord(id) { state.select(id); render(); }
function guide() {
  const node = element('div', 'inspector-guide');
  node.append(icon('document-search'), element('h3', '', 'Find your way back'), element('p', '', 'Search a word you remember, then select a result to read the original.'), element('hr'), element('p', '', 'Conversations are discovered from supported tools.'), element('p', '', 'Add a project for its memories and instructions.'), element('p', '', 'Copy a passage with its source for your next task.'), button('See available sources', () => showDialog('sources-dialog')));
  return node;
}
function highlight(node, text, term) {
  if (!term) { node.textContent = text; return 0; }
  let start = 0, count = 0, index;
  const lower = text.toLowerCase(), needle = term.toLowerCase();
  while ((index = lower.indexOf(needle, start)) !== -1) {
    node.append(document.createTextNode(text.slice(start, index)), element('mark', '', text.slice(index, index + term.length)));
    start = index + term.length; count++;
  }
  node.append(document.createTextNode(text.slice(start))); return count;
}
function renderMessages() {
  const body = $('#reader-messages'); if (!body || !state.selection) return;
  body.replaceChildren(); let matches = 0, shown = 0;
  for (const message of conversationMessages(state.selection)) {
    if (!roles.has(message.role)) continue;
    const block = element('article', 'message'); block.dataset.role = message.role;
    const text = element('p'); matches += highlight(text, message.text, readerFind); shown++;
    block.append(element('strong', '', message.role), text); body.append(block);
  }
  if (!shown) body.append(element('p', '', 'Choose a message type from Messages.'));
  if (readerFind) body.prepend(element('p', 'source-origin', matches ? `${matches} ${matches === 1 ? 'match' : 'matches'} in this conversation` : 'No matches in this conversation.'));
}
function conversationReader() {
  const toolbar = element('div', 'reader-toolbar'), menu = element('details');
  menu.append(element('summary', '', 'Messages ⌄'));
  const options = element('div', 'reader-menu');
  for (const role of ['You', 'Agent', 'Tool']) {
    const label = element('label'), input = document.createElement('input'); input.type = 'checkbox'; input.checked = roles.has(role);
    input.addEventListener('change', () => { input.checked ? roles.add(role) : roles.delete(role); renderMessages(); });
    label.append(input, document.createTextNode(` ${role}`)); options.append(label);
  }
  menu.append(options);
  const actions = element('div'), find = button('', () => { readerFindOpen = !readerFindOpen; renderDetail(); if (readerFindOpen) $('#reader-find').focus(); }, 'icon-button');
  find.setAttribute('aria-label', 'Find in conversation'); find.append(icon('search'));
  const more = element('details'); more.append(element('summary', '', '··· More ⌄'));
  const moreMenu = element('div', 'reader-menu'); moreMenu.style.right = '0';
  moreMenu.append(button('Copy with source', copySelected, ''), button('Reveal file', revealSource, '')); more.append(moreMenu);
  actions.append(find, more); toolbar.append(menu, actions); detailElement.append(toolbar);
  if (readerFindOpen) {
    const row = element('div', 'reader-find'), input = document.createElement('input'); input.type = 'search'; input.id = 'reader-find'; input.value = readerFind; input.placeholder = 'Find in conversation'; input.setAttribute('aria-label', 'Find in conversation');
    input.addEventListener('input', () => { readerFind = input.value; renderMessages(); });
    input.addEventListener('keydown', event => { if (event.key === 'Escape') { readerFindOpen = false; readerFind = ''; renderDetail(); } });
    row.append(input, button('×', () => { readerFindOpen = false; readerFind = ''; renderDetail(); }, 'icon-button')); detailElement.append(row);
  }
  const body = element('div', 'source-body'); body.id = 'reader-messages'; detailElement.append(body); renderMessages();
}
function renderDetail() {
  const record = state.selection; copyRequest++; copyStatus.textContent = ''; copyButton.disabled = !record || record.metadataOnly;
  $('.source-actions').hidden = !record; detailElement.replaceChildren();
  if (!record) { detailElement.append(guide()); return; }
  if (lastRecord !== record.id) { readerFind = ''; readerFindOpen = false; lastRecord = record.id; }
  const title = element('div', 'source-title');
  title.append(kindLabel(record), element('h3', '', record.title), element('p', 'source-location', record.location), element('p', 'source-origin', record.metadataOnly ? 'Message transcript unavailable' : `Original source · ${record.source}`));
  detailElement.append(title);
  if (record.kind === 'conversation' && !record.metadataOnly) conversationReader();
  else {
    const body = element('div', 'source-body'); body.append(element('p', 'source-evidence', record.text)); detailElement.append(body);
  }
}
function renderMap() {
  const groups = element('div', 'graph-groups');
  for (const source of [...new Set(state.results.map(record => record.source))]) {
    const group = element('div', 'graph-group'), branches = element('div', 'graph-branches'); group.append(element('strong', 'graph-source', source));
    for (const record of state.results.filter(entry => entry.source === source)) {
      const node = button('', () => selectRecord(record.id), `graph-record${state.selected === record.id ? ' is-selected' : ''}`);
      node.setAttribute('aria-pressed', String(state.selected === record.id)); node.append(kindLabel(record), element('p', '', record.title)); branches.append(node);
    }
    group.append(branches); groups.append(group);
  }
  resultsElement.append(groups);
}
function resetSearch() {
  state.selected = null; state.update({ query: '', kind: 'all', source: 'All sources' }); searchInput.value = ''; render(); searchInput.focus({ preventScroll: true });
}
function render() {
  const results = state.results;
  for (const control of $$('[data-preview-example]')) control.setAttribute('aria-pressed', String(control.dataset.previewExample === state.selected));
  $('#result-count').textContent = state.query ? `${results.length} ${results.length === 1 ? 'result' : 'results'}` : 'Recently updated';
  const explanation = $('#view-explanation'); explanation.hidden = state.view !== 'map'; explanation.textContent = 'Sources → matching passages. Connections show source membership.';
  resultPanel.setAttribute('aria-labelledby', `tab-${state.view}`); sourceFilter.value = state.source; resultsElement.replaceChildren();
  for (const control of $$('.filter-button')) { const active = control.dataset.kind === state.kind; control.classList.toggle('is-active', active); control.setAttribute('aria-pressed', String(active)); }
  for (const control of $$('.view-button')) { const active = control.dataset.view === state.view; control.classList.toggle('is-active', active); control.setAttribute('aria-selected', String(active)); control.tabIndex = active ? 0 : -1; }
  if (!results.length) {
    const empty = element('div', 'empty-state'); empty.append(icon('search'), element('h3', '', 'No results'), element('p', '', 'Try another word or a quoted phrase. Check the type and source filters, or open Sources to see what’s available.'), button('Clear filters', resetSearch)); resultsElement.append(empty);
  } else if (state.view === 'map') renderMap();
  else { const list = element('ul', 'result-list'); for (const record of results) { const li = element('li'); li.append(resultCard(record)); list.append(li); } resultsElement.append(list); }
  renderDetail();
}
function renderQuick() {
  const body = $('#quick-results'); body.replaceChildren();
  const items = quick.results.slice(0, 8);
  if (!items.length) { const empty = element('div', 'empty-state'); empty.append(element('h3', '', 'No matching local records'), element('p', '', 'Try a name, a project, or a short phrase.')); body.append(empty); }
  for (const record of items) {
    const row = button('', () => openQuickRecord(record), `quick-record${quick.selected === record.id ? ' is-selected' : ''}`);
    row.append(element('span', '', record.title), element('small', '', `${record.source} · ${record.metadataOnly ? 'Title only' : kinds[record.kind]}`)); body.append(row);
  }
}
function openQuick(focus = true) {
  quickFocused = focus; quickPanel.hidden = false; quick.update({ query: quickInput.value });
  if (!quick.selected) quick.selected = quick.results[0]?.id || null;
  renderQuick(); if (focus) quickInput.focus({ preventScroll: true });
}
function closeQuick() { quickPanel.hidden = true; quickFocused = false; }
function openQuickRecord(record) { state.reveal(record, quick.query); searchInput.value = state.query; render(); closeQuick(); }

$('#library-counts').textContent = `${conversationCount} conversations\n${contextCount} context files`;
$('#context-file-count').textContent = `${contextCount} context files · Sources`;
for (const source of [...new Set(records.map(record => record.source))].sort()) sourceFilter.append(new Option(source, source));
for (const source of [...new Set(records.map(record => record.source))]) $('#example-sources').append(element('div', 'source-row', `${source} · ${records.filter(record => record.source === source).length} example ${source.includes('Cursor') ? 'chat · Title only' : 'records'}`));
searchInput.addEventListener('input', () => { if (!searchInput.value) state.selected = null; state.update({ query: searchInput.value }); render(); });
sourceFilter.addEventListener('change', () => { state.update({ source: sourceFilter.value }); render(); });
for (const control of $$('.filter-button')) control.addEventListener('click', () => { state.update({ kind: control.dataset.kind }); render(); });
const viewButtons = $$('.view-button');
for (const control of viewButtons) {
  control.addEventListener('click', () => { state.update({ view: control.dataset.view }); render(); });
  control.addEventListener('keydown', event => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
    event.preventDefault(); const index = viewButtons.indexOf(control);
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? viewButtons.length - 1 : (index + (event.key === 'ArrowRight' ? 1 : -1) + viewButtons.length) % viewButtons.length;
    viewButtons[next].click(); viewButtons[next].focus();
  });
}
copyButton.addEventListener('click', copySelected); $('#reveal-source').addEventListener('click', revealSource);
$('#refresh-preview').addEventListener('click', () => { $('#app-status').textContent = 'Example sources are up to date'; setTimeout(() => { $('#app-status').textContent = 'Search stays on this Mac'; }, 2200); });
$('#open-quick-search').addEventListener('click', () => openQuick()); $('#close-quick').addEventListener('click', closeQuick);
quickInput.addEventListener('input', () => { quick.update({ query: quickInput.value }); if (!quick.selected) quick.selected = quick.results[0]?.id || null; renderQuick(); });
$('#open-workspace').addEventListener('click', () => { state.update({ query: quick.query, kind: 'all', source: 'All sources' }); searchInput.value = state.query; closeQuick(); render(); });
$('#preview-notch').addEventListener('change', event => { $('#notch-launcher').hidden = !event.target.checked; if (!event.target.checked) closeQuick(); });
$('#notch-launcher').addEventListener('click', () => openQuick()); $('#notch-launcher').addEventListener('mouseenter', () => openQuick(false));
for (const node of [$('#notch-launcher'), quickPanel]) node.addEventListener('mouseleave', () => { setTimeout(() => { if (!quickFocused && !quickPanel.matches(':hover') && !$('#notch-launcher').matches(':hover')) closeQuick(); }, 160); });
document.addEventListener('pointerdown', event => { if (!quickPanel.hidden && !quickPanel.contains(event.target) && !event.target.closest('#open-quick-search, #notch-launcher')) closeQuick(); });
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !quickPanel.hidden) { event.preventDefault(); closeQuick(); $('#open-quick-search').focus({ preventScroll: true }); return; }
  if (!quickPanel.hidden && quickPanel.contains(event.target) && ['ArrowUp', 'ArrowDown', 'Enter'].includes(event.key)) {
    event.preventDefault(); if (event.key === 'Enter') { const record = quick.selection || quick.results[0]; if (record) openQuickRecord(record); }
    else { quick.move(event.key === 'ArrowDown' ? 1 : -1); renderQuick(); } return;
  }
  if ((event.metaKey || event.ctrlKey) && event.shiftKey && event.code === 'Space') { event.preventDefault(); openQuick(); return; }
  if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') { event.preventDefault(); searchInput.focus({ preventScroll: true }); $('#preview').scrollIntoView({ behavior: 'instant' }); }
  if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'f' && state.selection?.kind === 'conversation' && !state.selection.metadataOnly) { event.preventDefault(); readerFindOpen = true; renderDetail(); $('#reader-find').focus(); }
});
for (const control of $$('[data-dialog]')) control.addEventListener('click', () => showDialog(control.dataset.dialog));
for (const control of $$('[data-local-action]')) control.addEventListener('click', () => localAction(control.dataset.localAction));
for (const control of $$('[data-appearance]')) control.addEventListener('click', () => {
  const theme = control.dataset.appearance; frame.dataset.theme = theme;
  for (const dialog of $$('.native-dialog')) dialog.dataset.theme = theme;
  for (const other of $$('[data-appearance]')) other.setAttribute('aria-pressed', String(other === control));
});
for (const dialog of $$('dialog')) {
  $('.dialog-close', dialog).addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', event => { if (event.target !== dialog) return; const bounds = dialog.getBoundingClientRect(); if (event.clientX < bounds.left || event.clientX > bounds.right || event.clientY < bounds.top || event.clientY > bounds.bottom) dialog.close(); });
}
for (const control of $$('[data-preview-example]')) control.addEventListener('click', () => {
  const record = records.find(record => record.id === control.dataset.previewExample);
  if (!record) return;
  state.reveal(record, ''); searchInput.value = state.query; closeQuick(); render();
  $('#example-status').textContent = `Opened example: ${record.title}`;
  const target = matchMedia('(max-width: 760px)').matches ? detailElement : frame;
  target.scrollIntoView({ behavior: 'instant', block: 'start' });
});
$('#copy-build').addEventListener('click', async () => {
  const status = $('#build-copy-status');
  try {
    await navigator.clipboard.writeText($('#build-commands').textContent.trim());
    status.textContent = 'Commands copied';
  } catch {
    status.textContent = 'Select the commands above to copy them.';
  }
});
render();
