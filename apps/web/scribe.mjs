const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };
const decode = (s) => s.replace(/&(#x[0-9a-f]+|#\d+|\w+);/gi, (m, e) => (e[0] === '#' ? String.fromCodePoint(e[1].toLowerCase() === 'x' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)) : ENTITIES[e] ?? m));
const attr = (tag, name) => tag.match(new RegExp(`\\s${name}="([^"]*)"`))?.[1];

export function parseStrokeFont(text) {
  const fontTag = text.match(/<font\b[^>]*>/)?.[0] || '';
  const faceTag = text.match(/<font-face\b[^>]*>/)?.[0] || '';
  const font = { em: +attr(faceTag, 'units-per-em') || 1000, glyphs: new Map() };
  font.defaultAdv = +attr(fontTag, 'horiz-adv-x') || font.em / 2;
  for (const [tag] of text.matchAll(/<glyph\b[^>]*>/g)) {
    const unicode = attr(tag, 'unicode');
    if (unicode === undefined) continue;
    const strokes = (attr(tag, 'd') || '').split('M').map((s) => s.trim()).filter(Boolean).map((s) => {
      const nums = s.replace(/L/g, ' ').trim().split(/[\s,]+/).map(Number);
      const pts = [];
      for (let i = 0; i + 1 < nums.length; i += 2) pts.push([nums[i], nums[i + 1]]);
      return pts;
    }).filter((pts) => pts.length);
    font.glyphs.set(decode(unicode), { adv: +(attr(tag, 'horiz-adv-x') ?? font.defaultAdv), strokes });
  }
  return font;
}

export async function loadStrokeFont(url) {
  return parseStrokeFont(await (await fetch(url)).text());
}

export function smooth(pts, step) {
  if (pts.length < 2) return pts.length ? [pts[0], [pts[0][0] + 0.5, pts[0][1] + 0.5]] : [];
  const out = [], P = [pts[0], ...pts, pts.at(-1)];
  for (let i = 1; i < P.length - 2; i++) {
    const [p0, p1, p2, p3] = [P[i - 1], P[i], P[i + 1], P[i + 2]];
    const n = Math.max(1, Math.ceil(Math.hypot(p2[0] - p1[0], p2[1] - p1[1]) / step));
    for (let j = 0; j < n; j++) {
      const t = j / n, t2 = t * t, t3 = t2 * t;
      out.push([0, 1].map((k) => 0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2 + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)));
    }
  }
  out.push(pts.at(-1));
  return out;
}

export function layoutLines(widths, maxWidth, space) {
  const lines = [];
  let width = 0;
  widths.forEach((w, i) => {
    if (!lines.length || (width && width + space + w > maxWidth)) { lines.push([]); width = 0; }
    lines.at(-1).push(i);
    width += (width ? space : 0) + w;
  });
  return lines;
}

export function nibOutline(ctx, pts, [nx, ny]) {
  ctx.beginPath();
  pts.forEach(([x, y], j) => (j ? ctx.lineTo(x + nx, y + ny) : ctx.moveTo(x + nx, y + ny)));
  for (let j = pts.length - 1; j >= 0; j--) ctx.lineTo(pts[j][0] - nx, pts[j][1] - ny);
  ctx.closePath(); ctx.fill('nonzero');
  ctx.beginPath(); pts.forEach(([x, y], j) => (j ? ctx.lineTo(x, y) : ctx.moveTo(x, y))); ctx.stroke();
}

export function animate({ total, draw, clock, onDone }) {
  const t0 = clock();
  const tick = () => {
    const ms = clock() - t0;
    draw(ms);
    if (ms < total) requestAnimationFrame(tick); else onDone?.();
  };
  requestAnimationFrame(tick);
}

export class Scribe {
  constructor(canvas, font, { size = 40, lineHeight = 1.3, nib = 0.06, angle = 35, ink = '#2a170b', speed = 860, wordPause = 80, linePause = 120, align = 'left' } = {}) {
    Object.assign(this, { canvas, font, size, lineHeight, nib, angle, ink, speed, wordPause, linePause, align });
    this.ctx = canvas.getContext('2d');
  }

  layout(text) {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const W = this.canvas.clientWidth;
    this.canvas.width = Math.round(W * dpr); this.canvas.height = Math.round(this.canvas.clientHeight * dpr);
    const k = (this.size / this.font.em) * dpr, pad = this.size * 0.14 * dpr;
    const space = (this.font.glyphs.get(' ')?.adv || this.font.defaultAdv) * k;
    const words = text.split(/\s+/).filter(Boolean).map((word) => {
      let adv = 0; const glyphs = [];
      for (const ch of word) { const g = this.font.glyphs.get(ch) || { adv: this.font.defaultAdv, strokes: [] }; glyphs.push({ g, x: adv }); adv += g.adv * k; }
      return { glyphs, width: adv };
    });
    const maxW = this.canvas.width - pad * 2;
    const lines = layoutLines(words.map((w) => w.width), maxW, space);
    const lh = this.size * this.lineHeight * dpr;
    const strokes = []; let t = 0;
    lines.forEach((line, li) => {
      const total = line.reduce((a, wi, i) => a + words[wi].width + (i ? space : 0), 0);
      let x = pad + (this.align === 'center' ? (maxW - total) / 2 : 0);
      const base = this.size * 0.85 * dpr + li * lh;
      for (const wi of line) {
        for (const { g, x: gx } of words[wi].glyphs) for (const s of g.strokes) {
          const pts = smooth(s.map(([px, py]) => [x + gx + px * k, base - py * k]), 1.1 * dpr);
          let L = 0;
          for (let i = 1; i < pts.length; i++) L += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
          const dur = Math.max(40, (L / (this.speed * dpr)) * 1000);
          strokes.push({ pts, start: t, dur }); t += dur + 18;
        }
        x += words[wi].width + space; t += this.wordPause;
      }
      t += this.linePause;
    });
    const a = (this.angle * Math.PI) / 180, half = (this.nib * this.size * dpr) / 2;
    this.n = [Math.cos(a) * half, -Math.sin(a) * half];
    this.hair = Math.max(0.8, dpr * 0.7);
    this.strokes = strokes; this.total = t; this.dpr = dpr;
    this.height = (lines.length - 1) * lh + this.size * 1.2 * dpr;
    return t;
  }

  drawTo(ms) {
    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.canvas.width, this.canvas.height);
    ctx.fillStyle = this.ink; ctx.strokeStyle = this.ink; ctx.lineWidth = this.hair; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    ctx.shadowColor = 'rgba(40,20,8,.4)'; ctx.shadowBlur = 1.4 * this.dpr;
    let tip = null;
    for (const s of this.strokes) {
      const t = Math.min(1, (ms - s.start) / s.dur);
      if (t <= 0) break;
      const pts = s.pts.slice(0, Math.max(1, Math.floor(t * (s.pts.length - 1))) + 1);
      nibOutline(ctx, pts, this.n);
      if (t < 1) tip = pts.at(-1);
    }
    ctx.shadowBlur = 0;
    if (tip) {
      const r = 6 * this.dpr, g = ctx.createRadialGradient(tip[0], tip[1], 0, tip[0], tip[1], r);
      g.addColorStop(0, 'rgba(20,10,4,.5)'); g.addColorStop(1, 'rgba(20,10,4,0)');
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(tip[0], tip[1], r, 0, 6.283); ctx.fill();
    }
  }

  write(text, { instant = false, clock = () => performance.now(), onDone } = {}) {
    const total = this.layout(text);
    if (instant) { this.drawTo(Infinity); onDone?.(); return; }
    animate({ total: total + 50, draw: (ms) => this.drawTo(ms), clock, onDone });
  }
}
