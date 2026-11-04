import { Painting } from './painter.mjs';
import { Pen } from './pen.mjs';
import { Scribe, loadStrokeFont } from './scribe.mjs';

const HURRY_KEYS = new Set([' ', 'ArrowDown', 'ArrowUp', 'PageDown', 'PageUp', 'End', 'Home']);
const MOMENTUM_GUARD = 450;
const HERO_DURATION = 11000;
const PINNED_DURATION = 9000;
const BACKDROP_DURATION = 7000;
const FAILSAFE = 30000;

const pair = (value, fallback) => (value ? value.split(',').map(Number) : fallback);
const clamp01 = (v) => Math.min(1, Math.max(0, v));

export function entrySection(hash) {
  let section;
  try { section = decodeURIComponent(hash.replace(/^#/, '')); } catch { return null; }
  return ['narratio', 'preview', 'sources', 'questions', 'close'].includes(section) ? section : null;
}

export function startStage() {
  const html = document.documentElement;
  const hash = new URLSearchParams(location.hash.slice(1));
  const still = hash.has('still');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let instant = still || reduced;
  const initialSection = entrySection(location.hash);
  let stillProgress = still ? clamp01(parseFloat(hash.get('still')) || 1) : 1;
  html.classList.add('painted');
  if (instant) html.classList.add('still-art');
  if ('scrollRestoration' in history) history.scrollRestoration = 'manual';

  let vt = 0, boost = 0, held = false, canHurry = true, heldAt = 0, holdY = 0;
  const clock = () => instant ? Infinity : vt;
  const block = (event) => {
    if (!held) return;
    event.preventDefault();
    if (canHurry && performance.now() - heldAt > MOMENTUM_GUARD) boost = Math.min(1.6, boost + 0.35);
  };
  const onKey = (event) => { if (HURRY_KEYS.has(event.key) && !event.target.closest?.('input, textarea, button, a, summary')) block(event); };
  const keep = () => { if (held && Math.abs(scrollY - holdY) > 0.5) scrollTo(0, holdY); };

  let travelUntil = initialSection ? performance.now() + 1800 : 0;
  const travel = () => { travelUntil = performance.now() + 1800; release(); };
  document.addEventListener('click', (event) => { if (event.target.closest?.('a[href^="#"]')) travel(); });
  document.addEventListener('keydown', (event) => { if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') travel(); });

  function hold({ toTop = false, hurry = true } = {}) {
    if (held || instant || document.querySelector?.('dialog[open]') || performance.now() < travelUntil) return false;
    held = true; canHurry = hurry; boost = 0; heldAt = performance.now();
    if (toTop) scrollTo(0, 0);
    holdY = scrollY;
    html.classList.add('held');
    addEventListener('wheel', block, { passive: false });
    addEventListener('touchmove', block, { passive: false });
    addEventListener('keydown', onKey);
    addEventListener('scroll', keep);
    clearTimeout(hold.failsafe);
    hold.failsafe = setTimeout(release, FAILSAFE);
    return true;
  }

  function release() {
    if (!held) return;
    held = false;
    html.classList.remove('held');
    removeEventListener('wheel', block); removeEventListener('touchmove', block);
    removeEventListener('keydown', onKey); removeEventListener('scroll', keep);
    clearTimeout(hold.failsafe);
  }

  const fontReady = loadStrokeFont('assets/fonts/EMSAllure.svg').catch(() => null);

  const scenes = [...document.querySelectorAll('[data-scene]')].map((el) => ({
    el,
    mode: el.dataset.mode,
    container: el.closest('.pin') || el,
    painting: new Painting(el.querySelector('canvas.paint'), {
      src: el.dataset.src, decor: el.dataset.decor,
      focus: pair(el.dataset.focus, [0.5, 0.5]), portraitFocus: pair(el.dataset.portraitFocus), lite: hash.has('lite'),
    }),
    penCanvas: el.querySelector('canvas.pen'),
    writings: [...el.querySelectorAll('[data-write]')],
    state: 'idle', entered: false, local: 0, written: false, writing: false, width: 0, height: 0,
  }));

  function placeOverlays(scene, rects) {
    for (const node of scene.el.querySelectorAll('[data-rect]')) {
      const rect = rects[node.dataset.rect];
      if (!rect) continue;
      const [x, y, w, h] = rect;
      Object.assign(node.style, { left: `${x * 100}%`, top: `${y * 100}%`, width: `${w * 100}%`, height: `${h * 100}%` });
      const rotation = rects[`${node.dataset.rect}Rotation`];
      if (rotation) node.style.transform = `rotate(${rotation}rad)`;
    }
  }

  async function makeScribes(scene) {
    const font = await fontReady;
    if (!font) { scene.writings.forEach((w) => w.classList.add('unwritten')); return; }
    scene.scribes = scene.writings.map((node) => {
      const canvas = node.querySelector('canvas');
      const text = node.querySelector('.ink-text').textContent.trim();
      const scribe = new Scribe(canvas, font, {
        size: parseFloat(getComputedStyle(node).fontSize) || 40, ink: node.dataset.ink || '#22140a',
        align: node.dataset.align || 'left', lineHeight: +node.dataset.lineHeight || 1.3,
        speed: +node.dataset.speed || 860,
      });
      return { node, canvas, text, scribe };
    });
    sizeScribes(scene);
  }

  function sizeScribes(scene) {
    for (const s of scene.scribes || []) {
      s.scribe.size = parseFloat(getComputedStyle(s.node).fontSize) || s.scribe.size;
      s.canvas.style.height = '';
      s.scribe.layout(s.text);
      s.canvas.style.height = `${Math.ceil(s.scribe.height / s.scribe.dpr)}px`;
      s.scribe.layout(s.text);
      s.scribe.drawTo(scene.written ? Infinity : -1);
    }
  }

  async function prepare(scene) {
    scene.state = 'preparing';
    try {
      const rects = await scene.painting.prepare();
      placeOverlays(scene, rects);
      scene.width = innerWidth; scene.height = innerHeight;
      if (scene.penCanvas) scene.pen = new Pen(scene.penCanvas);
      await makeScribes(scene);
      scene.state = 'ready';
      if (instant || (initialSection && scene.mode === 'time')) finishInstantly(scene);
    } catch {
      scene.state = 'failed';
      scene.el.classList.add('unpainted', 'lettered');
      scene.writings.forEach((w) => w.classList.add('unwritten'));
      if (scene.mode === 'time') release();
    }
  }

  function finishInstantly(scene) {
    scene.painting.setProgress(stillProgress);
    scene.painting.paint(Infinity);
    applyClasses(scene, stillProgress);
    if (stillProgress < 0.8) return;
    scene.pen?.write({ instant: true });
    scene.pen?.redraw();
    for (const s of scene.scribes || []) s.scribe.write(s.text, { instant: true });
    scene.written = true;
  }

  async function finish() {
    instant = true; stillProgress = 1; html.classList.add('still-art'); release();
    await Promise.all(scenes.map(async (scene) => {
      if (scene.state === 'idle') await prepare(scene);
      else if (scene.state === 'ready') finishInstantly(scene);
      // An in-flight prepare observes instant mode when it completes.
    }));
  }

  function applyClasses(scene, p, caughtUp = true) {
    if (p >= 0.92 && caughtUp) scene.el.classList.add('glazed');
    if (p > 0.86 && caughtUp) scene.el.classList.add('lettered');
  }

  function writeAll(scene) {
    if (scene.writing || scene.written) return;
    if (!scene.scribes?.length) { scene.written = true; return; }
    if (!hold({ hurry: true }) && !instant) return;
    scene.writing = true;
    const next = (i) => {
      if (instant) { scene.writing = false; finishInstantly(scene); release(); return; }
      if (i >= scene.scribes.length) { scene.writing = false; scene.written = true; release(); return; }
      const s = scene.scribes[i];
      s.scribe.write(s.text, { clock, onDone: () => next(i + 1) });
    };
    next(0);
  }

  function progressFor(scene, vh, step) {
    const r = scene.container.getBoundingClientRect();
    const ready = scene.state === 'ready';
    if (ready && scene.mode !== 'time' && !scene.entered && r.top < vh * 0.85) scene.entered = true;
    if (ready && (scene.mode === 'time' || scene.entered) && scene.painting.lag < 1500) scene.local += step;
    if (scene.mode === 'time') return { p: (scene.local - 300) / HERO_DURATION, settled: true, r };
    const timeP = scene.local / (scene.mode === 'pinned' ? PINNED_DURATION : BACKDROP_DURATION);
    if (scene.mode === 'pinned') {
      const travel = Math.max(1, r.height - vh);
      return { p: Math.max((vh - r.top) / (travel * 0.85 + vh), timeP), settled: r.top <= 1 && r.bottom >= vh - 1, r };
    }
    const first = scene.writings[0]?.getBoundingClientRect();
    const inView = first ? first.top >= 0 && first.top < vh * 0.7 : true;
    return { p: Math.max((vh - r.top) / (vh * 1.3), timeP), settled: inView, r };
  }

  function update(scene, vh, step) {
    const { p, settled, r } = progressFor(scene, vh, step);
    if (scene.state === 'idle' && r.top < vh * 2.5 && r.bottom > -vh) prepare(scene);
    if (scene.state !== 'ready') return;
    const visible = r.bottom > -vh * 0.25 && r.top < vh * 1.25;
    scene.painting.setProgress(p);
    if (visible || scene.painting.lag > 0) scene.painting.paint(held && boost > 0.1 ? 28 : 10);
    const current = scene.painting.p, caughtUp = scene.painting.caughtUp;
    applyClasses(scene, current, caughtUp);
    if (!caughtUp) return;
    if (scene.mode === 'time') {
      if (current > 0.8 && scene.pen && !scene.pen.started) scene.pen.write({ clock, onDone: () => { scene.written = true; release(); } });
    } else if (current > (scene.mode === 'pinned' ? 0.9 : 0.6) && settled && !held) {
      writeAll(scene);
    }
  }

  let resizeTimer;
  addEventListener('resize', () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => {
      for (const scene of scenes) {
        if (scene.state !== 'ready') continue;
        const widthChanged = Math.abs(innerWidth - scene.width) > 2;
        const heightChanged = Math.abs(innerHeight - scene.height) / scene.height > 0.15;
        if (!widthChanged && !heightChanged) continue;
        scene.state = 'preparing';
        scene.painting.prepare().then((rects) => {
          placeOverlays(scene, rects);
          scene.width = innerWidth; scene.height = innerHeight;
          scene.pen?.redraw();
          sizeScribes(scene);
          scene.state = 'ready';
          if (instant) scene.painting.paint(Infinity);
        });
      }
    }, 250);
  });

  if (instant) {
    if (still || !('IntersectionObserver' in window)) scenes.forEach(prepare);
    else {
      const observer = new IntersectionObserver((entries) => {
        for (const entry of entries) if (entry.isIntersecting) {
          const scene = scenes.find((s) => s.container === entry.target);
          if (scene?.state === 'idle') prepare(scene);
          observer.unobserve(entry.target);
        }
      }, { rootMargin: '100% 0px' });
      scenes.forEach((s) => observer.observe(s.container));
    }
    return { hold, release, finish, isInstant: () => instant };
  }

  if (initialSection) document.getElementById(initialSection)?.scrollIntoView({ behavior: 'instant', block: 'start' });
  if (!initialSection && scenes[0]?.mode === 'time') hold({ toTop: true, hurry: true });
  let last = performance.now();
  const tick = (now) => {
    if (instant) return;
    const dt = Math.min(64, now - last); last = now;
    boost = Math.max(0, boost - dt / 700);
    const step = dt * (1 + boost * 5);
    vt += step;
    const vh = innerHeight;
    for (const scene of scenes) update(scene, vh, step);
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
  return { hold, release, finish, isInstant: () => instant };
}
