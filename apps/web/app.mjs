import { contextPacket, kinds, searchArchive } from './archive.mjs';

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
const searchInput = $('#archive-search');
const resultsElement = $('#archive-results');
const detailElement = $('#source-detail');
const countElement = $('#result-count');
const copyButton = $('#copy-context');
const copyStatus = $('#copy-status');
const resultPanel = $('#result-panel');
const state = { query: '', kind: 'all', view: 'results', selected: null };
let visibleRecords = [];
let selectedRecord = null;
let copyRequest = 0;

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function kindLabel(record) {
  const label = element('span', 'record-kind caption-5', kinds[record.kind]);
  label.dataset.kind = record.kind;
  return label;
}

const dateFormatter = new Intl.DateTimeFormat('en', { day: 'numeric', month: 'short', timeZone: 'UTC' });
const longDateFormatter = new Intl.DateTimeFormat('en', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' });

function resultCard(record) {
  const button = element('button', `result-card${state.selected === record.id ? ' is-selected' : ''}`);
  button.type = 'button';
  button.dataset.recordId = record.id;
  button.setAttribute('aria-pressed', String(state.selected === record.id));
  const top = element('span', 'result-card-top');
  const date = element('time', 'record-date caption-5', dateFormatter.format(new Date(record.date)));
  date.dateTime = record.date;
  top.append(kindLabel(record), date);
  button.append(
    top,
    element('h3', 'title-3', record.title),
    element('p', 'result-excerpt body-6', record.excerpt),
    element('span', 'record-source caption-5', record.source),
  );
  return button;
}

function selectRecord(id) {
  if (!visibleRecords.some((record) => record.id === id)) return;
  state.selected = id;
  for (const button of $$('[data-record-id]', resultsElement)) {
    const selected = button.dataset.recordId === id;
    button.classList.toggle('is-selected', selected);
    button.setAttribute('aria-pressed', String(selected));
  }
  renderDetail();
}

function renderDetail() {
  selectedRecord = visibleRecords.find((record) => record.id === state.selected) || null;
  copyRequest += 1;
  copyStatus.textContent = '';
  copyButton.disabled = !selectedRecord;
  detailElement.replaceChildren();
  if (!selectedRecord) {
    detailElement.append(
      element('h3', 'title-2', 'No source selected'),
      element('p', 'body-6 source-historical', 'Choose another search or filter to find a passage.'),
    );
    return;
  }
  detailElement.append(
    kindLabel(selectedRecord),
    element('h3', 'title-2', selectedRecord.title),
    element('p', 'source-location caption-5', selectedRecord.location),
    element('p', 'source-evidence', selectedRecord.text),
    element('p', 'source-historical caption-5', 'Original example passage. Verify its current applicability.'),
  );
}

function renderMap() {
  const groups = element('div', 'graph-groups');
  for (const source of [...new Set(visibleRecords.map((record) => record.source))]) {
    const group = element('div', 'graph-group');
    const sourceNode = element('div', 'graph-source caption-4', source);
    const branches = element('div', 'graph-branches');
    for (const record of visibleRecords.filter((entry) => entry.source === source)) {
      const button = element('button', `graph-record${state.selected === record.id ? ' is-selected' : ''}`);
      button.type = 'button';
      button.dataset.recordId = record.id;
      button.setAttribute('aria-pressed', String(state.selected === record.id));
      button.append(kindLabel(record), element('p', 'caption-1', record.title));
      branches.append(button);
    }
    group.append(sourceNode, branches);
    groups.append(group);
  }
  resultsElement.append(groups);
}

function renderEmpty() {
  const empty = element('div', 'empty-state');
  const symbol = element('span', 'empty-symbol', '⌕');
  symbol.setAttribute('aria-hidden', 'true');
  const reset = element('button', 'reset-search button-sm', 'Return to the archive');
  reset.type = 'button';
  reset.addEventListener('click', () => {
    state.query = '';
    state.kind = 'all';
    searchInput.value = '';
    render();
    searchInput.focus();
  });
  empty.append(
    symbol,
    element('h3', 'title-2', 'No matching passages'),
    element('p', 'body-6', 'No example passages match this search and filter. Try “local”, “research”, or “context”.'),
    reset,
  );
  resultsElement.append(empty);
}

function render() {
  visibleRecords = searchArchive(state.query, state.kind, state.view);
  if (!visibleRecords.some((record) => record.id === state.selected)) state.selected = visibleRecords[0]?.id || null;
  countElement.textContent = `${visibleRecords.length} example ${visibleRecords.length === 1 ? 'passage' : 'passages'}`;
  $('#view-explanation').textContent = state.view === 'map' ? 'Connections show source membership' : state.view === 'timeline' ? 'Recorded dates, newest first' : 'Original source evidence';
  resultPanel.setAttribute('aria-labelledby', `tab-${state.view}`);
  resultsElement.replaceChildren();
  for (const button of $$('.filter-button')) {
    const active = button.dataset.kind === state.kind;
    button.classList.toggle('is-active', active);
    button.setAttribute('aria-pressed', String(active));
  }
  for (const button of $$('.view-button')) {
    const active = button.dataset.view === state.view;
    button.classList.toggle('is-active', active);
    button.setAttribute('aria-selected', String(active));
    button.tabIndex = active ? 0 : -1;
  }
  if (visibleRecords.length === 0) renderEmpty();
  else if (state.view === 'map') renderMap();
  else {
    const list = element('ul', 'result-list');
    let lastDate = '';
    for (const record of visibleRecords) {
      if (state.view === 'timeline') {
        const date = longDateFormatter.format(new Date(record.date));
        if (date !== lastDate) {
          const dateItem = element('li', 'timeline-label caption-4', date);
          list.append(dateItem);
          lastDate = date;
        }
      }
      const item = element('li');
      item.append(resultCard(record));
      list.append(item);
    }
    resultsElement.append(list);
  }
  renderDetail();
}

searchInput.addEventListener('input', () => {
  state.query = searchInput.value;
  render();
});

resultsElement.addEventListener('click', (event) => {
  const button = event.target.closest('[data-record-id]');
  if (button) selectRecord(button.dataset.recordId);
});

for (const button of $$('.filter-button')) {
  button.addEventListener('click', () => {
    state.kind = button.dataset.kind;
    render();
  });
}

const viewButtons = $$('.view-button');
for (const button of viewButtons) {
  button.addEventListener('click', () => {
    state.view = button.dataset.view;
    render();
  });
  button.addEventListener('keydown', (event) => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
    event.preventDefault();
    const index = viewButtons.indexOf(button);
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? viewButtons.length - 1 : (index + (event.key === 'ArrowRight' ? 1 : -1) + viewButtons.length) % viewButtons.length;
    viewButtons[next].click();
    viewButtons[next].focus();
  });
}

copyButton.addEventListener('click', async () => {
  if (!selectedRecord) return;
  const requested = ++copyRequest;
  const packet = contextPacket(selectedRecord);
  try {
    if (!navigator.clipboard?.writeText) throw new Error('Clipboard unavailable');
    await navigator.clipboard.writeText(packet);
    if (requested === copyRequest) copyStatus.textContent = 'Copied with its source.';
  } catch {
    if (requested === copyRequest) copyStatus.textContent = 'Copy is unavailable. Select the passage text instead.';
  }
});

const menuToggle = $('.menu-toggle');
const mobileNavigation = $('#mobile-navigation');
function closeMenu(restoreFocus = false) {
  mobileNavigation.classList.remove('is-open');
  mobileNavigation.inert = true;
  mobileNavigation.setAttribute('aria-hidden', 'true');
  menuToggle.setAttribute('aria-expanded', 'false');
  menuToggle.setAttribute('aria-label', 'Open navigation');
  document.body.classList.remove('menu-is-open');
  if (restoreFocus) menuToggle.focus();
}
menuToggle.addEventListener('click', () => {
  if (menuToggle.getAttribute('aria-expanded') === 'true') return closeMenu(true);
  mobileNavigation.inert = false;
  mobileNavigation.setAttribute('aria-hidden', 'false');
  mobileNavigation.classList.add('is-open');
  menuToggle.setAttribute('aria-expanded', 'true');
  menuToggle.setAttribute('aria-label', 'Close navigation');
  document.body.classList.add('menu-is-open');
  $('a', mobileNavigation).focus();
});
for (const link of $$('a', mobileNavigation)) link.addEventListener('click', () => closeMenu());
for (const link of $$('.navigation a')) link.addEventListener('click', () => closeMenu());
document.addEventListener('keydown', (event) => {
  if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') {
    event.preventDefault();
    closeMenu();
    searchInput.focus();
    $('#preview').scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' });
  }
  if (event.key === 'Escape' && menuToggle.getAttribute('aria-expanded') === 'true') closeMenu(true);
  if (event.key === 'Tab' && menuToggle.getAttribute('aria-expanded') === 'true') {
    const focusable = [menuToggle, ...$$('a', mobileNavigation)];
    const first = focusable[0];
    const last = focusable.at(-1);
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  }
});
matchMedia('(min-width: 761px)').addEventListener('change', (event) => { if (event.matches) closeMenu(); });

for (const trigger of $$('[data-dialog]')) trigger.addEventListener('click', () => $(`#${trigger.dataset.dialog}`).showModal());
for (const dialog of $$('dialog')) {
  $('.dialog-close', dialog).addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', (event) => {
    if (event.target !== dialog) return;
    const bounds = dialog.getBoundingClientRect();
    if (event.clientX < bounds.left || event.clientX > bounds.right || event.clientY < bounds.top || event.clientY > bounds.bottom) dialog.close();
  });
}

const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
if ('IntersectionObserver' in window && !reducedMotion.matches) {
  document.documentElement.classList.add('js');
  const sectionObserver = new IntersectionObserver((entries) => {
    for (const entry of entries) if (entry.isIntersecting) {
      entry.target.classList.add('is-visible');
      sectionObserver.unobserve(entry.target);
    }
  }, { threshold: 0.12 });
  for (const section of $$('.reveal')) sectionObserver.observe(section);
  const wordObserver = new IntersectionObserver((entries) => {
    for (const entry of entries) if (entry.isIntersecting) {
      entry.target.classList.add('is-visible');
      wordObserver.unobserve(entry.target);
    }
  }, { threshold: 0.7, rootMargin: '0px 0px -12% 0px' });
  let wordIndex = 0;
  for (const line of $$('.reveal-line')) {
    const words = line.textContent.split(' ');
    line.replaceChildren();
    for (const word of words) {
      const span = element('span', 'word', word);
      span.style.transitionDelay = `${Math.min(wordIndex * 60, 360)}ms`;
      line.append(span, document.createTextNode(' '));
      wordObserver.observe(span);
      wordIndex += 1;
    }
  }
  reducedMotion.addEventListener('change', (event) => {
    if (!event.matches) return;
    document.documentElement.classList.remove('js');
    sectionObserver.disconnect();
    wordObserver.disconnect();
  });
}

if ('IntersectionObserver' in window) {
  const navigationLinks = $$('.desktop-links a');
  const navigationObserver = new IntersectionObserver((entries) => {
    for (const entry of entries) if (entry.isIntersecting) {
      for (const link of navigationLinks) {
        if (link.hash === `#${entry.target.id}`) link.setAttribute('aria-current', 'location');
        else link.removeAttribute('aria-current');
      }
    }
  }, { rootMargin: '-15% 0px -55% 0px' });
  for (const section of $$('main > section[id]')) navigationObserver.observe(section);
}

render();
