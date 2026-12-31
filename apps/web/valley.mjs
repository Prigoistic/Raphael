import { mountDesktop } from './desktop.mjs';
import { agents, projects, commandSteps, editFor, findMatches, citation, patchLines, projectTile, sessionRows } from './projects.mjs';
import { replay as tokenReplay, tokenBreakdown } from './memory-graph.mjs';
import './flowers.mjs';

const arch = document.querySelector('.arch');
function loadArch() {
  for (const image of arch.querySelectorAll('image[data-src]')) {
    image.setAttribute('href', image.dataset.src);
  }
}
if ('IntersectionObserver' in window) {
  const observer = new IntersectionObserver(entries => {
    if (!entries.some(entry => entry.isIntersecting)) return;
    observer.disconnect();
    loadArch();
  }, { rootMargin: '600px 0px' });
  observer.observe(arch);
} else {
  loadArch();
}

const get = id => document.getElementById(id);
const menu = get('open-menu');
function toggleMenu(open) {
  menu.setAttribute('aria-expanded', String(open));
  get('links').classList.toggle('expanded', open);
}
menu.onclick = () => {
  const open = menu.getAttribute('aria-expanded') === 'false';
  toggleMenu(open);
  if (open) get('links').querySelector('a').focus();
};
document.addEventListener('click', e => {
  if (!menu.contains(e.target)) toggleMenu(false);
});
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true') {
    toggleMenu(false);
    menu.focus();
  }
});
document.querySelectorAll('dialog').forEach(dialog => {
  dialog.querySelector('.close').onclick = () => dialog.close();
  dialog.addEventListener('click', e => {
    if (e.target === dialog) {
      const {left,right,top,bottom} = dialog.getBoundingClientRect();
      if (e.clientX < left || e.clientX > right || e.clientY < top || e.clientY > bottom) dialog.close();
    }
  });
});
const copyBrew = get('copy-brew');
let copyTimer;
const brewModes = document.querySelectorAll('[data-brew]');
const installHint = get('brew-hint').innerHTML;
for (const mode of brewModes) {
  mode.onclick = () => {
    const upgrading = mode.dataset.brew === 'upgrade';
    for (const button of brewModes) button.setAttribute('aria-pressed', String(button === mode));
    get('brew-commands').hidden = upgrading;
    get('upgrade-commands').hidden = !upgrading;
    get('brew-hint').innerHTML = upgrading
      ? 'Quit Raphael before upgrading. ' + installHint
      : installHint;
    copyBrew.querySelector('span').textContent = 'Copy';
  };
}
copyBrew.onclick = async () => {
  const commands = document.querySelector('.brew pre code:not([hidden])');
  const label = copyBrew.querySelector('span');
  clearTimeout(copyTimer);
  try {
    await navigator.clipboard.writeText(commands.textContent);
    label.textContent = 'Copied';
  } catch {
    window.getSelection()?.selectAllChildren(commands);
    label.textContent = 'Copy manually';
  }
  copyTimer = setTimeout(() => { label.textContent = 'Copy'; }, 3000);
};

const waitlist = get('waitlist');
const form = waitlist.querySelector('form');
const result = get('wait-result');
const confetti = get('wait-confetti');

function celebratePreview() {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  for (let i = 0; i < 32; i++) {
    const piece = document.createElement('i');
    const side = i % 2 ? 1 : -1;
    const distance = side * (15 + Math.random() * 34);
    const top = -12 - Math.random() * 34;
    const turn = side * (140 + Math.random() * 400);
    confetti.append(piece);
    const flight = piece.animate([
      { transform: 'translate(0, 0) rotate(0deg)', opacity: 0 },
      { transform: `translate(${distance * .65}cqw, ${top}px) rotate(${turn / 2}deg)`, opacity: 1, offset: .36 },
      { transform: `translate(${distance}cqw, 30px) rotate(${turn}deg)`, opacity: 0 }
    ], { duration: 900 + Math.random() * 410, delay: Math.random() * 110, easing: 'ease-out' });
    flight.onfinish = () => piece.remove();
  }
}

for (const trigger of document.querySelectorAll('[data-join]')) {
  trigger.onclick = () => waitlist.showModal();
}
form.onsubmit = event => {
  event.preventDefault();
  form.reset();
  form.hidden = true;
  result.hidden = false;
  waitlist.setAttribute('aria-labelledby', 'wait-preview');
  get('wait-preview').focus({ preventScroll: true });
  waitlist.scrollTop = 0;
  celebratePreview();
};
get('wait-done').onclick = () => waitlist.close();
waitlist.onclose = () => {
  form.reset();
  form.hidden = false;
  result.hidden = true;
  waitlist.setAttribute('aria-labelledby', 'wait-title');
  confetti.querySelectorAll('i').forEach(piece => piece.remove());
};

for (const el of document.querySelectorAll('[data-policy]')) el.onclick = () => get('policy').showModal();
get('credits').onclick = () => get('art').showModal();
const set = (id, value) => { get(id).textContent = value; };
function button(parent, text, handler) {
  const el = document.createElement('button');
  el.textContent = text;
  el.onclick = handler;
  parent.append(el);
  return el;
}
function agentMark(id) {
  const mark = document.createElement('i');
  mark.className = 'agent ' + id;
  mark.setAttribute('aria-hidden', 'true');
  return mark;
}

for (const [id, agent] of Object.entries(agents)) {
  const row = document.createElement('li');
  row.title = agent.name + (agent.indexed ? ' · Searchable conversations' : ' · Terminal detection');
  row.setAttribute('aria-label', row.title);
  row.append(agentMark(id), agent.name);
  get('agent-list').append(row);
}

const input = get('search');
function markProject(id, project) {
  get(id).querySelectorAll('button').forEach((el, i) => el.setAttribute('aria-pressed', String(projects[i] === project)));
}

function spaceMark(item) {
  const {color, rows} = projectTile(item);
  const tile = document.createElement('i');
  tile.className = 'space-mark';
  tile.setAttribute('aria-hidden', 'true');
  tile.style.backgroundColor = color;
  for (const lit of rows.flat()) {
    const cell = document.createElement('i');
    if (lit) cell.className = 'lit';
    tile.append(cell);
  }
  return tile;
}


const devices = document.querySelector('.devices');
const passed = new Set();
let companion;
let completed = 0;
let filter = null;

function label(text, className) {
  const node = document.createElement('span');
  node.className = className;
  node.textContent = text;
  return node;
}

const switcher = document.querySelector('.device-switch');
const compact = matchMedia('(max-width: 700px)');
function showScreen(screen, focus = false) {
  devices.dataset.screen = screen;
  for (const control of switcher.children) {
    control.setAttribute('aria-pressed', String(control.dataset.screen === screen));
  }
  if (focus && compact.matches) {
    const device = devices.querySelector('.' + screen);
    device.tabIndex = -1;
    device.focus({preventScroll:true});
    device.scrollIntoView({block:'center'});
  }
}
for (const control of switcher.children) {
  control.onclick = () => showScreen(control.dataset.screen);
}
const budgets = Object.keys(tokenReplay.budgets);
const budgetButtons = budgets.map(budget =>
  button(get('budget'), budget, () => desktop.setBudget(budget))
);
let currentBudget;
function renderTokens(budget) {
  if (currentBudget === budget) return;
  currentBudget = budget;
  budgetButtons.forEach((el,i) => el.setAttribute('aria-pressed', String(budgets[i] === budget)));
  const data = tokenBreakdown(budget);
  for (const key of ['full','once','reply']) {
    const count = data[key].toLocaleString('en-US');
    set('token-' + key, count);
    set('tablet-' + key, count);
  }
  set('token-delta', data.perSearch.percent + '%');
  set('search-direction', data.perSearch.direction);
  set('session-delta', data.perSession.percent + '%');
  set('session-direction', data.perSession.direction);
  set('shorter-count', data.shorter + ' of ' + tokenReplay.searches);
  set('tablet-used', data.reply.toLocaleString('en-US'));
  set('tablet-budget', budget + ' reply budget');
  set('tablet-count', tokenReplay.searches + ' searches replayed');
  for (const el of [get('tokens'),get('overview')]) {
    el.style.setProperty('--used', data.reply / data.full);
    el.style.setProperty('--once', data.once / data.full);
  }
}

function onUpdate(item, budget) {
  renderTokens(budget);
  if (companion === item) {
    if (passed.size !== completed) reportCompanion();
    return;
  }
  companion = item;
  if (filter !== item) filter = null;
  renderSession();
  for (const layer of devices.querySelectorAll('[data-layer]')) showLayer(layer, true);
  review(true);
  showMemory(false);
  renderStory(item);
  renderShell(item);
}
function openSession(item) {
  desktop.select(item);
  showMemory(false);
  review(true);
}
function review(changes) {
  get('pad-diff').hidden = !changes;
  document.querySelector('.tablet .v2-pane').hidden = changes;
  get('pad-changes').setAttribute('aria-pressed', String(changes));
  get('pad-terminal').setAttribute('aria-pressed', String(!changes));
}
function memoryView(tab) {
  for (const button of devices.querySelectorAll('[data-view]')) {
    button.setAttribute('aria-pressed', String(button.dataset.view === tab));
  }
  get('overview').hidden = tab !== 'overview';
  get('notes-view').hidden = tab !== 'notes';
  get('index-view').hidden = tab !== 'index';
}
function showMemory(open) {
  get('pad-note').hidden = !open;
  for (const control of devices.querySelectorAll('[data-memory],.rail-memory')) {
    control.setAttribute('aria-pressed', String(open));
  }
  if (open) memoryView('overview');
  if (!open && get('pad-note').contains(document.activeElement)) get('pad-terminal').focus({preventScroll:true});
}
function toggleMemory() {
  showMemory(get('pad-note').hidden);
}
function filterBy(item) {
  filter = filter === item ? null : item;
  renderLists();
}

for (const rail of devices.querySelectorAll('.v2-rail')) {
  rail.append(get('v2-sidebar').content.cloneNode(true));
  const phone = rail.closest('.inbox');
  const spaces = rail.querySelector('.space-rows');
  const list = rail.querySelector('.agent-rows');
  list.id = phone ? 'pocket' : 'pad-agents';
  spaces.id = phone ? 'mobile-spaces' : 'pad-spaces';
  if (!phone) rail.querySelector('.rail-memory').id = 'pad-memory';
  else {
    rail.querySelector('[data-collapse]').remove();
    rail.querySelector('h3').textContent = 'Inbox';
    rail.querySelector('h3:last-of-type').firstChild.textContent = '';
    rail.querySelector('.rail-memory').replaceChildren(label('', 'wing'), 'Memory graph');
    rail.querySelector('.rail-memory').setAttribute('aria-label', 'View project memory graph');
    rail.querySelector('h3').append(label('','unread'));
  }
  rail.querySelector('.rail-memory').onclick = phone ? () => {
    showMemory(true);
    showScreen('tablet', true);
  } : toggleMemory;
  rail.querySelector('.clear-space').onclick = () => {
    const active = spaces.querySelector('[aria-pressed=true]');
    filterBy(null);
    active?.focus({preventScroll:true});
  };
  for (const item of projects) {
    const space = button(spaces, item.name, () => filterBy(item));
    space.setAttribute('aria-label', 'Filter by ' + item.name);
    space.prepend(spaceMark(item));
    if (!phone) space.append(label('⎇ ' + item.branch, 'branch-name'));
    const delta = label('+1 ', 'delta');
    delta.append(label('−1','deleted'));
    if (!phone) space.append(delta);
    const session = button(list, item.review, () => {
      openSession(item);
      if (phone) showScreen('conversation', true);
    });
    session.dataset.project = item.name;
    session.setAttribute('aria-label', item.name + ' · ' + agents[item.mobileAgent].name + ' · ' + item.review);
    if (phone) {
      const title = label(item.question, 'session-title');
      title.append(label(item.name + ' · ' + agents[item.mobileAgent].name, 'session-meta'));
      session.replaceChildren(title);
    }
    session.prepend(agentMark(item.mobileAgent));
    session.append(label('', 'age'), label('', 'state-dot'));
  }
}

function renderLists() {
  const focused = document.activeElement;
  const rows = sessionRows(filter, passed);
  const waiting = rows.filter(row => row.status === 'Needs you').length;
  devices.querySelector('.unread').textContent = waiting || '';
  for (const rail of devices.querySelectorAll('.v2-rail')) {
    markProject(rail.querySelector('.space-rows').id, filter);
    const clear = rail.querySelector('.clear-space');
    clear.hidden = !filter;
    clear.textContent = filter ? filter.name + ' ×' : '';
    clear.setAttribute('aria-label','Clear space filter');
    const list = rail.querySelector('.agent-rows');
    const buttons = [...list.querySelectorAll('button')];
    list.querySelectorAll('.group-label').forEach(el => el.remove());
    for (const el of buttons) el.hidden = true;
    let group;
    for (const {item,status} of rows) {
      if (group !== status) {
        group = status;
        const total = rows.filter(row => row.status === group).length;
        list.append(label(group + '  ' + total,'group-label'));
      }
      const row = buttons.find(el => el.dataset.project === item.name);
      row.hidden = false;
      row.setAttribute('aria-pressed', String(item === companion));
      row.querySelector('.age').textContent = passed.has(item) ? 'now' : item.age;
      row.querySelector('.state-dot').className = 'state-dot ' + status.toLowerCase().replace(' ','-');
      list.append(row);
    }
  }
  if (focused?.matches('.agent-rows button') && !focused.hidden) focused.focus({preventScroll:true});
}

for (const item of projects) {
  const row = button(get('index-projects'), item.name, () => openSession(item));
  row.prepend(spaceMark(item));
  row.append(label(item.branch,'branch-name'));
}
for (const pane of devices.querySelectorAll('.v2-pane')) {
  pane.append(get('v2-terminal').content.cloneNode(true));
  pane.querySelector('.source-link').onclick = () => showSource(companion);
}
get('mobile-source').onclick = get('pad-reason').onclick = () => showSource(companion);
get('to-inbox').onclick = () => {
  showScreen('inbox', true);
  if (!compact.matches) get('pocket').querySelector('button:not([hidden])')?.focus({preventScroll:true});
};
get('view-change').onclick = () => {
  showMemory(false);
  review(true);
  showScreen('tablet',true);
  get('fold-file').focus({preventScroll:true});
  if (!compact.matches) get('pad-diff').scrollIntoView({block:'nearest'});
};

function reportCompanion() {
  completed = passed.size;
  const ran = passed.has(companion);
  const state = ran ? 'Done' : companion.status;
  for (const el of devices.querySelectorAll('[data-value="state"]')) {
    el.classList.toggle('waiting', state === 'Needs you');
    el.textContent = state;
  }
  for (const el of devices.querySelectorAll('.test-command')) {
    el.disabled = ran;
    el.querySelector('span').textContent = companion.testCommand;
    el.setAttribute('aria-label', 'Run tests · ' + companion.testCommand);
  }
  for (const el of devices.querySelectorAll('.shell-result,#tablet-status')) {
    el.textContent = ran ? 'Passed · ' + companion.test : '';
  }
  renderLists();
}

function renderSession() {
  const {mobileAgent, name, query} = companion;
  const agent = agents[mobileAgent];
  const {before, after} = editFor(companion);
  const values = {
    ...companion, path:'~/GitHub/' + name.toLowerCase(), agent:agent.name,
    query:'("' + query + '")', deleted:before, added:after,
  };
  for (const el of devices.querySelectorAll('[data-value]')) {
    const key = el.dataset.value;
    if (key !== 'state') el.textContent = values[key];
  }
  get('mobile-logo').className = 'agent ' + mobileAgent;
  for (const el of devices.querySelectorAll('.pane-heading .agent, .shell-brand .agent, #pad-logo')) {
    el.className = 'agent ' + mobileAgent;
  }
  get('pad-logo').setAttribute('aria-label', agent.name);
  get('graph-reviewer').className = 'agent ' + mobileAgent;
  get('graph-reviewer').setAttribute('aria-label', agent.name);
  for (const el of devices.querySelectorAll('.hub, .chip')) el.prepend(spaceMark(companion));
  get('tablet-patch').replaceChildren(...patchLines(companion).map(({text,number,sign}) => {
    const row = document.createElement('div');
    row.dataset.sign = sign;
    row.append(label(sign === '+' ? '' : number, 'old'), label(sign === '−' ? '' : number,'new'), label(sign,'sign'), text);
    return row;
  }));
  get('tablet-patch').hidden = false;
  get('fold-file').setAttribute('aria-expanded','true');
  reportCompanion();
}

for (const control of devices.querySelectorAll('.test-command')) {
  control.onclick = () => {
    passed.add(companion);
    desktop.select(companion);
    control.nextElementSibling.tabIndex = -1;
    control.nextElementSibling.focus({preventScroll:true});
  };
}
for (const trigger of devices.querySelectorAll('[data-memory]')) trigger.onclick = toggleMemory;
for (const trigger of devices.querySelectorAll('[data-view]')) trigger.onclick = () => memoryView(trigger.dataset.view);
function showLayer(trigger, visible) {
  trigger.setAttribute('aria-pressed', String(visible));
  for (const el of devices.querySelectorAll('.map .' + trigger.dataset.layer)) el.toggleAttribute('hidden', !visible);
}
for (const trigger of devices.querySelectorAll('[data-layer]')) {
  trigger.onclick = () => showLayer(trigger, trigger.getAttribute('aria-pressed') !== 'true');
}
get('pad-changes').onclick = () => review(get('pad-diff').hidden);
get('pad-terminal').onclick = () => review(false);
get('close-diff').onclick = () => {
  review(false);
  get('pad-changes').focus({preventScroll:true});
};
get('close-memory').onclick = () => showMemory(false);
get('pad-source').onclick = get('original-note').onclick = () => showSource(companion);
get('global-note').onclick = () => {
  memoryView('notes');
  devices.querySelector('[data-view=notes]').focus({preventScroll:true});
};
get('fold-file').onclick = () => {
  const patch = get('tablet-patch');
  patch.hidden = !patch.hidden;
  get('fold-file').setAttribute('aria-expanded', String(!patch.hidden));
};
const collapse = devices.querySelector('[data-collapse]');
collapse.onclick = get('expand-rail').onclick = () => {
  const rail = collapse.closest('.v2-rail');
  rail.hidden = !rail.hidden;
  get('expand-rail').hidden = !rail.hidden;
  (rail.hidden ? get('expand-rail') : collapse).focus({preventScroll:true});
};
devices.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !get('pad-note').hidden) {
    showMemory(false);
    get('pad-terminal').focus({preventScroll:true});
  }
});
const projectPicker = get('shell-project');
for (const item of projects) projectPicker.add(new Option(item.name, item.name));
projectPicker.onchange = () => openSession(projects[projectPicker.selectedIndex]);

let stepIndex = 0;
const commandButtons = commandSteps(projects[0]).map(({tool,label:description}, i) => {
  const control = button(get('command-list'), '', () => {
    stepIndex = i;
    renderShell(companion);
  });
  control.append(label(tool, 'verb'),label(description,'command-label'));
  control.setAttribute('aria-label', tool + ' · ' + description);
  const arrow = label('→', 'prompt-arrow');
  arrow.setAttribute('aria-hidden', 'true');
  control.append(arrow);
  return control;
});
function renderShell(item) {
  const steps = commandSteps(item);
  const step = steps[stepIndex];
  projectPicker.value = item.name;
  commandButtons.forEach((el,i) => el.setAttribute('aria-pressed', String(i === stepIndex)));
  set('shell-path','~/GitHub/' + item.name.toLowerCase());
  set('shell-branch',item.branch);
  set('shell-command','raphael ' + step.tool + ' ' + step.args);
  const output = get('shell-lines');
  output.replaceChildren();
  for (const [name,value] of step.lines) {
    const row = document.createElement('div');
    row.append(label(name,'output-title'), value);
    output.append(row);
  }
  set('shell-progress','Example ' + (stepIndex + 1) + ' / ' + steps.length);
  const next = steps[stepIndex + 1];
  get('shell-next').querySelector('span').textContent = next ? next.label : 'Review the change';
}
get('shell-next').onclick = () => {
  if (stepIndex === commandButtons.length - 1) desktop.reviewChange();
  else {
    stepIndex++;
    renderShell(companion);
  }
};

const route = document.querySelector('.route');
function connectSteps() {
  // Keep the gold lines attached when fonts load or the lanes stack.
  const anchors = id => {
    const {offsetLeft:x, offsetTop:y, offsetWidth:w, offsetHeight:h} = get(id);
    return {x,y,midX:x+w/2,midY:y+h/2,right:x+w,bottom:y+h};
  };
  const [instruction,request,decision,change] = ['instruction','request','decision','change'].map(anchors);
  const paths = route.querySelectorAll('path');
  const lines = compact.matches ? [
    [instruction,request],[request,decision],[decision,change]
  ].map(([from,to]) => `M${from.midX} ${from.bottom} V${to.y}`) : [
    `M${instruction.right} ${instruction.midY} H${decision.midX-16} q16 0 16 16 V${decision.y}`,
    `M${request.midX} ${request.y} V${decision.bottom}`,
    `M${decision.right} ${decision.midY} H${change.midX-16} q16 0 16 16 V${change.y}`
  ];
  paths.forEach((path,i) => path.setAttribute('d',lines[i]));
}
new ResizeObserver(connectSteps).observe(route);
function replay() {
  route.classList.remove('playing');
  connectSteps();
  route.classList.add('playing');
}
function renderStory(item) {
  markProject('examples', item);
  const story = {...item, ...editFor(item)};
  for (const field of route.querySelectorAll('[data-story]')) field.textContent = story[field.dataset.story];
  if (route.classList.contains('playing')) replay();
  else connectSteps();
}
for (const item of projects) button(get('examples'), item.name, () => openSession(item));
get('instruction').onclick = () => showSource(companion);
get('decision').onclick = () => get('reveal').click();
get('change').onclick = () => desktop.reviewChange();
const desktop = mountDesktop({spaceMark, showSource, openSearch, passed, onUpdate});
if ('IntersectionObserver' in window) {
  route.classList.add('armed');
  // Reset only on a full exit so small scrolls around the trigger don't interrupt the handoff.
  const observer = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) route.classList.remove('playing');
      else if (entry.intersectionRatio >= .2 || entry.intersectionRect.height >= entry.rootBounds?.height * .5) {
        route.classList.add('playing');
      }
    }
  }, {threshold:[0,.1,.2]});
  observer.observe(route);
}

function showSource(item) {
  set('source-project', item.name);
  set('quote', item.rule);
  set('citation', 'Sample session · ' + citation(item));
  set('copied', '');
  get('evidence').showModal();
}
get('copy').onclick = async () => {
  try {
    await navigator.clipboard.writeText(get('quote').textContent + '\n' + get('citation').textContent);
    set('copied', 'Copied with source.');
  } catch {
    set('copied', 'Clipboard unavailable. Select the passage and source above to copy them.');
  }
};

function search(query) {
  input.value = query;
  const hits = findMatches(query);
  const results = get('results');
  results.replaceChildren();
  set('matches', hits.length ? 'Memory · ' + hits.length : 'No matches. Try “backup” or clear the search.');
  get('passage').hidden = !hits.length;
  function pick(item) {
    [...results.children].forEach((row, i) => row.setAttribute('aria-pressed', String(item === hits[i])));
    const term = query.trim().toLowerCase();
    const at = item.rule.toLowerCase().indexOf(term);
    const excerpt = get('excerpt');
    excerpt.textContent = item.rule;
    if (term && at >= 0) {
      const match = document.createElement('mark');
      match.textContent = item.rule.slice(at, at + term.length);
      excerpt.replaceChildren(item.rule.slice(0, at), match, item.rule.slice(at + term.length));
    }
    set('location', citation(item));
    get('inspect').onclick = () => showSource(item);
  }
  for (const item of hits) {
    const row = button(results, item.title, () => pick(item));
    const meta = document.createElement('span');
    meta.textContent = item.name;
    row.prepend(agentMark('claude'));
    row.append(meta);
  }
  if (hits.length) pick(hits[0]);
}
input.oninput = () => search(input.value);
input.onkeydown = event => {
  const first = get('results').firstElementChild;
  if (first && event.key === 'ArrowDown') first.focus();
  if (first && event.key === 'Enter') get('inspect').click();
};
get('results').onkeydown = e => {
  if (e.key === 'ArrowDown') e.target.nextElementSibling?.focus();
  if (e.key === 'ArrowUp') (e.target.previousElementSibling || input).focus();
};
function openSearch() {
  search(companion.query.split(' ')[0]);
  get('finder').showModal();
  input.focus();
  input.select();
}
for (const trigger of document.querySelectorAll('[data-search]')) trigger.onclick = openSearch;
document.addEventListener('keydown', e => {
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k' && !document.querySelector('dialog[open]')) {
    e.preventDefault();
    openSearch();
  }
});

const terrace = document.querySelector('.terrace');
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  terrace.classList.add('waiting');
  const entrance = new IntersectionObserver(([entry]) => {
    if (entry.isIntersecting) {
      terrace.classList.remove('waiting');
      entrance.disconnect();
    }
  });
  entrance.observe(terrace);
}
const heading = document.querySelector('.closing h2');
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const words = heading.innerHTML.split(/( |<br>)/);
  heading.innerHTML = words.map((word,i) => i%2 ? word : '<span style="--i:'+i+'">'+word+'</span>').join('');
  const observer = new IntersectionObserver(([entry]) => {
    if (entry.isIntersecting) {
      heading.classList.add('visible');
      observer.disconnect();
    }
  });
  observer.observe(heading);
}
