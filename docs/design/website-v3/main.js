const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const WING = ["................","...........#####","........########","......#########.","....##########..","...#########....","..########......",".#######...####.",".######..#######","#######.#######.","######.######...","#####.#####.....","####.####.......","###.###.........","##.##...........","#.#............."];
$$('[data-wing]').forEach(e => e.innerHTML = `<svg viewBox="0 0 16 16" aria-hidden="true" fill="currentColor">${WING.flatMap((r, y) => [...r].map((c, x) => c === '#' ? `<circle cx="${x + .5}" cy="${y + .5}" r=".42"/>` : '')).join('')}</svg>`);
$$('[data-join]').forEach(f => f.addEventListener('submit', e => { e.preventDefault(); $('output', f).textContent = 'This is a mockup, so nothing was sent.'; }));

const agents = [['claude', 'Claude Code'], ['codex', 'Codex'], ['agy', 'Antigravity']];
const questions = [
  { q: 'How do we retry?', a: ['With a random delay on every retry.', 'Fixed delays made all clients return', 'at the same moment.'], from: ['Claude Code', 'Monday 09:41'], s: ['Every client waits the same two seconds, so they all come back at once. ', 'Add a random delay to each retry.', ' That spreads them out.'] },
  { q: 'Where do tests go?', a: ['Next to the code they test, not in a', 'separate folder.'], from: ['You, to Codex', '15 December'], s: ['Please move that. ', 'I want tests next to the code they test', ', so they get deleted together too.'] },
  { q: 'Why two snapshots?', a: ['The newest one can be half written when', 'a machine stops. The one before it is', 'always complete.'], from: ['Codex', '8 December'], s: ['If power goes while it is writing, the newest file is broken. ', 'Keep the last two', ', and delete older ones only after a good write.'] }];
let qi = 0, ai = 1, run = 0;
const buttons = (box, names, now, set) => { box.innerHTML = names.map((n, i) => `<button aria-pressed="${i === now}">${n}</button>`).join(''); $$('button', box).forEach((b, i) => b.onclick = () => { $$('button', box).forEach(x => x.setAttribute('aria-pressed', x === b)); set(i); }); };
const calm = matchMedia('(prefers-reduced-motion:reduce)').matches;
async function answer(still) {
  const me = ++run, x = questions[qi], out = $('[data-aout]');
  $('[data-amark]').className = 'mk ' + agents[ai][0]; $('[data-aname]').textContent = agents[ai][1];
  $('[data-shead]').textContent = `${x.from[0]}, ${x.from[1]}`; $('[data-sbody]').innerHTML = `${x.s[0]}<mark>${x.s[1]}</mark>${x.s[2]}`;
  const lines = [`<span class="in">&gt; ${x.q}</span>`, '', `<span class="gold">◆ From ${x.from[1]}</span>`, '', ...x.a.map((l, i) => (i ? '  ' : '<span class="dot">●</span> ') + l)];
  if (still || calm) { out.innerHTML = lines.join('\n'); return; }
  for (let i = 1; i <= lines.length; i++) { if (me !== run) return; out.innerHTML = lines.slice(0, i).join('\n'); await new Promise(r => setTimeout(r, 70)); }
}
buttons($('[data-questions]'), questions.map(x => x.q), qi, i => { qi = i; answer(); });
buttons($('[data-agents]'), agents.map(a => a[1]), ai, i => { ai = i; answer(); });
answer(true);

const pane = (mk, name, st, t) => `<div><div class="bar"><i class="mk ${mk}"></i><b>${name}</b><span>${st}</span></div><pre>${t}</pre></div>`;
const sessions = [
  ['Needs you', 'codex', 'Review the retry change', 'now', () => pane('codex', 'Codex', 'needs you', `<span class="in">&gt; Review Claude's change to the upload queue.</span>\n\n<span class="dot">•</span> Read queue.rs and retry.rs\n<span class="dot">•</span> The delay is right. The last attempt has no limit.\n\n<span class="gold">Run this command?</span>\n<span class="in">cargo test retry</span>\n\n<span class="in">› Yes</span>\n  No, tell Codex what to do`)],
  ['Working', 'claude', 'Random delay on retries', '4m', () => pane('claude', 'Claude Code', 'working', `<span class="in">&gt; Give the last attempt a limit too.</span>\n\n<span class="gold">◆ 3 notes from orbit</span>\n\n<span class="dot">●</span> Read(src/retry.rs)\n<span class="dot">●</span> Update(src/retry.rs)\n  <em>6 added, 1 removed</em>\n\n<span class="dot">●</span> Bash(cargo test retry)\n  38 tests, all <em>ok</em>\n\n<span class="dot">●</span> The last attempt now stops after 30 seconds.\n\n<span style="color:var(--copper)">✻ Checking the email sender…</span>`) + pane('shell', 'Tests', 'zsh', `<span class="in">$ cargo test retry</span>\n\nspreads_out_retries ..... <em>ok</em>\nstops_after_the_limit ... <em>ok</em>\nkeeps_order ............. <em>ok</em>\n\n<span class="in">$</span> `)],
  ['Working', 'agy', 'Tidy the sidebar', '11m', () => pane('agy', 'Antigravity', 'working', `<span class="in">&gt; Remember which groups are folded.</span>\n\n<span class="dot">●</span> Reading sidebar.rs`)],
  ['Done', 'claude', 'Release notes', '2h', () => pane('claude', 'Claude Code', 'done', `<span class="in">&gt; Write the release notes for 0.4.</span>\n\n<span class="dot">●</span> Wrote CHANGELOG.md\n  <em>18 added</em>`)]];
let last = '', html = ''; sessions.forEach((s, i) => { if (s[0] !== last) html += `<h3>${last = s[0]}</h3>`; html += `<button class="${s[0] === 'Needs you' ? 'need' : ''}" aria-pressed="${i === 1}"><i class="mk ${s[1]}"></i>${s[2]}<span>${s[3]}</span></button>`; });
$('[data-sessions]').innerHTML = html; $('[data-panes]').innerHTML = sessions[1][4]();
$$('[data-sessions] button').forEach((b, i, all) => b.onclick = () => { all.forEach(x => x.setAttribute('aria-pressed', x === b)); $('[data-panes]').innerHTML = sessions[i][4](); });

const N = [['s', 880, 345, 'Random delay on retries', 'Monday, with Claude Code. Changed two files and kept one decision.'], ['s', 1010, 420, 'Email sender', 'Thursday, with Codex. Used the decision from Monday.'], ['s', 700, 235, 'Snapshot cleanup', '8 December, with Codex. Kept one decision.'], ['d', 930, 480, 'Retry with a random delay', 'Decided on Monday. Used by two sessions since.'], ['d', 790, 190, 'Keep two snapshots', 'Decided on 8 December.'], ['f', 800, 300, 'queue.rs', 'Changed by one session.'], ['f', 960, 235, 'retry.rs', 'Changed by two sessions.'], ['f', 1085, 310, 'email.rs', 'Changed by one session.'], ['s', 1030, 540, 'Review the retry change', 'Now, with Codex. It was given the decision from Monday.']];
const E = [[0, 3], [1, 3], [8, 3], [0, 5], [0, 6], [1, 6], [1, 7], [2, 4], [2, 5]], G = $('[data-graph]'), C = { s: ['#ffffff', 9], d: ['#d3da4a', 13], f: ['#aeb6b8', 6] };
const spark = (x, y, r) => `M${x} ${y - r * 1.7}Q${x} ${y} ${x + r * 1.7} ${y}Q${x} ${y} ${x} ${y + r * 1.7}Q${x} ${y} ${x - r * 1.7} ${y}Q${x} ${y} ${x} ${y - r * 1.7}`;
G.innerHTML = E.map(([a, b]) => `<line x1="${N[a][1]}" y1="${N[a][2]}" x2="${N[b][1]}" y2="${N[b][2]}"/>`).join('') + N.map(n => `<g tabindex="0" role="button" aria-label="${n[3]}"><circle cx="${n[1]}" cy="${n[2]}" r="34" fill="transparent"/><path class="star" d="${spark(n[1], n[2], C[n[0]][1] * 1.25)}" fill="${C[n[0]][0]}"/><circle class="star" cx="${n[1]}" cy="${n[2]}" r="${C[n[0]][1] * .55}" fill="${C[n[0]][0]}"/><text x="${n[1] + (n[1] === 880 ? -20 : 20)}" text-anchor="${n[1] === 880 ? 'end' : 'start'}" y="${n[2] + 6}">${n[3]}</text></g>`).join('');
const show = i => { const near = new Set([i, ...E.filter(e => e.includes(i)).flat()]); $$('g', G).forEach((g, k) => { g.classList.toggle('off', !near.has(k)); g.classList.toggle('on', near.has(k)); }); $$('line', G).forEach((l, k) => l.classList.toggle('on', E[k].includes(i))); $('[data-gsay]').innerHTML = `<strong>${N[i][3]}</strong><br>${N[i][4]}`; };
$$('g', G).forEach((g, i) => { g.onpointerenter = g.onfocus = g.onclick = () => show(i); }); show(3);

const procs = [['Claude Code', 'Random delay on retries', 252], ['Codex', 'Review the retry change', 71], ['Antigravity', 'Tidy the sidebar', 664]];
const draw = () => $('[data-procs]').innerHTML = procs.map(p => `<tr><td>${p[0]}</td><td>${p[1]}</td><td>${Math.floor(p[2] / 60)}:${String(p[2] % 60).padStart(2, '0')}</td></tr>`).join('');
draw(); setInterval(() => { procs.forEach(p => p[2]++); draw(); }, 1000);
$('[data-quit]').onclick = e => { const gone = $('[data-mini]').classList.toggle('gone'); e.currentTarget.innerHTML = gone ? 'Open it again' : 'Quit Raphael <kbd>⌘Q</kbd>'; };
