export const STAGES = [
  { name: 'Imprimatura', w: 0.06 },
  { name: 'Sinopia', w: 0.2 },
  { name: 'Abbozzo', w: 0.24 },
  { name: 'Pittura', w: 0.42 },
  { name: 'Velatura', w: 0.08 },
];

export function stageAt(p) {
  let start = 0;
  for (let index = 0; index < STAGES.length; index++) {
    const end = start + STAGES[index].w;
    if (p < end || index === STAGES.length - 1) return { index, fraction: Math.min(1, Math.max(0, (p - start) / STAGES[index].w)) };
    start = end;
  }
}

export function rng(seed) {
  return () => {
    seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function blur(src, w, h, r) {
  if (r < 1) return src.slice();
  const a = src.slice(), b = new Float32Array(src.length), n = 2 * r + 1;
  const clampX = (x) => Math.min(w - 1, Math.max(0, x)), clampY = (y) => Math.min(h - 1, Math.max(0, y));
  for (let pass = 0; pass < 3; pass++) {
    for (let y = 0; y < h; y++) for (let c = 0; c < 3; c++) {
      const row = y * w * 3; let acc = 0;
      for (let i = -r; i <= r; i++) acc += a[row + clampX(i) * 3 + c];
      for (let x = 0; x < w; x++) {
        b[row + x * 3 + c] = acc / n;
        acc += a[row + clampX(x + r + 1) * 3 + c] - a[row + clampX(x - r) * 3 + c];
      }
    }
    for (let x = 0; x < w; x++) for (let c = 0; c < 3; c++) {
      let acc = 0;
      for (let i = -r; i <= r; i++) acc += b[(clampY(i) * w + x) * 3 + c];
      for (let y = 0; y < h; y++) {
        a[(y * w + x) * 3 + c] = acc / n;
        acc += b[(clampY(y + r + 1) * w + x) * 3 + c] - b[(clampY(y - r) * w + x) * 3 + c];
      }
    }
  }
  return a;
}

export function luminance(rgb, w, h) {
  const L = new Float32Array(w * h);
  for (let i = 0; i < w * h; i++) L[i] = 0.3 * rgb[i * 3] + 0.59 * rgb[i * 3 + 1] + 0.11 * rgb[i * 3 + 2];
  return L;
}

export function gradient(L, w, h, x, y) {
  x = Math.min(w - 2, Math.max(1, x | 0)); y = Math.min(h - 2, Math.max(1, y | 0));
  const p = (i, j) => L[(y + j) * w + (x + i)];
  const gx = -p(-1, -1) - 2 * p(-1, 0) - p(-1, 1) + p(1, -1) + 2 * p(1, 0) + p(1, 1);
  const gy = -p(-1, -1) - 2 * p(0, -1) - p(1, -1) + p(-1, 1) + 2 * p(0, 1) + p(1, 1);
  return [gx, gy];
}

const at = (rgb, w, h, x, y) => {
  const i = (Math.min(h - 1, Math.max(0, y | 0)) * w + Math.min(w - 1, Math.max(0, x | 0))) * 3;
  return [rgb[i], rgb[i + 1], rgb[i + 2]];
};
const diff = (a, b) => Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) + Math.abs(a[2] - b[2]);

function patchNoise(w, h, cell, rand) {
  const gw = Math.ceil(w / cell) + 2, gh = Math.ceil(h / cell) + 2;
  const g = Array.from({ length: gw * gh }, rand);
  return (x, y) => {
    const fx = Math.max(0, x) / cell, fy = Math.max(0, y) / cell, ix = fx | 0, iy = fy | 0, tx = fx - ix, ty = fy - iy;
    const v = (i, j) => g[Math.min(gh - 1, iy + j) * gw + Math.min(gw - 1, ix + i)];
    return (v(0, 0) * (1 - tx) + v(1, 0) * tx) * (1 - ty) + (v(0, 1) * (1 - tx) + v(1, 1) * tx) * ty;
  };
}

function groundStrokes(w, h, rand) {
  const ground = [154, 101, 53], out = [];
  const count = Math.round(130 * Math.max(0.4, (w * h) / (680 * 425)));
  for (let i = 0; i < count; i++) {
    const y = rand() * h, x = rand() * w * 0.9 - w * 0.05, len = w * (0.25 + rand() * 0.35), tilt = (rand() - 0.5) * 0.25;
    const pts = [];
    for (let k = 0; k <= 5; k++) pts.push(x + (len * k) / 5, y + Math.sin(k * 0.8 + i) * 4 + (tilt * len * k) / 5);
    const tone = 0.8 + rand() * 0.35;
    out.push({ pts, col: ground.map((c) => c * tone), R: 18 + rand() * 16, alpha: 0.2, seed: (rand() * 1e9) | 0, wash: true });
  }
  return out;
}

function sinopiaStrokes(src, raw, w, h, rand) {
  const L = luminance(blur(src, w, h, 1), w, h), out = [];
  for (let y = 2; y < h - 2; y += 2) for (let x = 2; x < w - 2; x += 2) {
    const [gx, gy] = gradient(L, w, h, x, y), m = Math.hypot(gx, gy);
    if (m > 45 && rand() < Math.min(1, m / 180)) {
      const dx = -gy / m, dy = gx / m, len = 2.5 + rand() * 4;
      out.push({ pts: [x - dx * len, y - dy * len, x + dx * len, y + dy * len], col: [138, 44, 24], R: 0.6, alpha: 0.85, line: true, seed: (rand() * 1e9) | 0, key: y + rand() * 60 });
    }
  }
  for (let y = 3; y < h - 3; y += 4) for (let x = 3; x < w - 3; x += 4) {
    const i = y * w + x;
    const l = raw ? 0.3 * raw[i * 4] + 0.59 * raw[i * 4 + 1] + 0.11 * raw[i * 4 + 2] : L[i];
    if (l < 60 && rand() < 0.22) {
      const len = 1.8 + rand() * 2;
      out.push({ pts: [x - len, y - len, x + len, y + len], col: [128, 52, 30], R: 0.4, alpha: 0.45, line: true, seed: (rand() * 1e9) | 0, key: y + rand() * 60 });
    }
  }
  return out.sort((a, b) => a.key - b.key);
}

const RADII = [16, 8, 4, 2, 1];
const CAPS = [Infinity, Infinity, 24000, 34000, 40000];
const THRESHOLDS = [0, 10, 12, 14, 16];

function curvedStroke(ref, L, w, h, x, y, c, R, rand) {
  const pts = [x, y];
  let cx = x, cy = y, ldx = 0, ldy = 0;
  const maxLen = R >= 8 ? 6 : R >= 4 ? 7 : R >= 2 ? 6 : 4;
  for (let i = 1; i <= maxLen; i++) {
    if (i > 2 && diff(at(ref, w, h, cx, cy), c) > 54) break;
    const [gx, gy] = gradient(L, w, h, cx, cy), m = Math.hypot(gx, gy);
    let dx, dy;
    if (m < 4) {
      if (!ldx && !ldy) { const a = (rand() - 0.5) * 0.9; dx = Math.cos(a); dy = Math.sin(a); }
      else { dx = ldx; dy = ldy; }
    } else { dx = -gy / m; dy = gx / m; }
    if (dx * ldx + dy * ldy < 0) { dx = -dx; dy = -dy; }
    if (ldx || ldy) { dx = 0.55 * dx + 0.45 * ldx; dy = 0.55 * dy + 0.45 * ldy; const l = Math.hypot(dx, dy) || 1; dx /= l; dy /= l; }
    cx += dx * R; cy += dy * R;
    if (cx < -R || cy < -R || cx > w + R || cy > h + R) break;
    pts.push(cx, cy); ldx = dx; ldy = dy;
  }
  return pts;
}

function paintStrokes(src, w, h, rand, density) {
  const blocking = [], painting = [];
  let prev = null;
  RADII.forEach((R, li) => {
    const ref = blur(src, w, h, Math.max(1, Math.round(R * 0.9)));
    const L = luminance(ref, w, h);
    const noise = patchNoise(w, h, 70, rand);
    const step = Math.max(1.5, R), edge = li === 0 ? step : 0;
    let layer = [];
    for (let y = step / 2 - edge; y < h + edge; y += step) for (let x = step / 2 - edge; x < w + edge; x += step) {
      const px = x + (rand() - 0.5) * step, py = y + (rand() - 0.5) * step;
      const c = at(ref, w, h, px, py);
      const detail = prev ? diff(c, at(prev, w, h, px, py)) : 999;
      if (detail >= THRESHOLDS[li]) layer.push({ x: px, y: py, c, detail });
    }
    const cap = CAPS[li] * density;
    if (layer.length > cap) { layer.sort((a, b) => b.detail - a.detail); layer = layer.slice(0, Math.round(cap)); }
    const out = layer.map(({ x, y, c }) => {
      const j = 1 + (rand() - 0.5) * 0.1;
      return {
        pts: curvedStroke(ref, L, w, h, x, y, c, R, rand),
        col: [c[0] * j, c[1] * j * (1 + (rand() - 0.5) * 0.04), c[2] * j],
        R, alpha: R >= 8 ? 0.88 : 0.92, seed: (rand() * 1e9) | 0, key: noise(x, y) * 0.75 + rand() * 0.25,
      };
    });
    out.sort((a, b) => a.key - b.key);
    (li < 2 ? blocking : painting).push(...out);
    prev = ref;
  });
  return [blocking, painting];
}

export function planStrokes(src, raw, w, h, { seed = 1234, density = 1 } = {}) {
  const rand = rng(seed);
  const ground = groundStrokes(w, h, rand);
  const sinopia = sinopiaStrokes(src, raw, w, h, rand);
  const [blocking, painting] = paintStrokes(src, w, h, rand, density);
  return [ground, sinopia, blocking, painting, []];
}

export function drawStroke(ctx, st, s) {
  const r = rng(st.seed);
  const P = [];
  for (let i = 0; i < st.pts.length; i += 2) P.push([st.pts[i] * s, st.pts[i + 1] * s]);
  if (P.length === 1) { const a = (r() - 0.5) * 1.2; P.push([P[0][0] + Math.cos(a) * st.R * s * 1.3, P[0][1] + Math.sin(a) * st.R * s * 1.3]); }
  const clamp = (v) => Math.max(0, Math.min(255, v)) | 0;
  if (st.line) {
    ctx.strokeStyle = `rgba(${clamp(st.col[0])},${clamp(st.col[1])},${clamp(st.col[2])},${st.alpha * (0.6 + r() * 0.4)})`;
    ctx.lineWidth = Math.max(0.7, st.R * s * (0.7 + r() * 0.6));
    ctx.beginPath(); ctx.moveTo(P[0][0], P[0][1]); ctx.lineTo(P[1][0], P[1][1]); ctx.stroke();
    return;
  }
  const N = P.map((p, i) => {
    const q = P[Math.min(i + 1, P.length - 1)], o = P[Math.max(i - 1, 0)];
    const dx = q[0] - o[0], dy = q[1] - o[1], l = Math.hypot(dx, dy) || 1;
    return [-dy / l, dx / l];
  });
  const width = st.R * 2 * s;
  const K = st.R >= 8 ? 9 : st.R >= 4 ? 7 : st.R >= 2 ? 4 : 3;
  ctx.lineWidth = Math.max(0.8, (width / K) * 1.8);
  for (let k = 0; k < K; k++) {
    const t = (k + 0.5) / K - 0.5;
    const off = t * width * (0.88 + r() * 0.24);
    const keep = Math.max(2, Math.round(P.length * (st.wash ? 0.45 + r() * 0.55 : 1 - Math.abs(t) * r() * 0.9)));
    const jit = (r() - 0.5) * 22;
    ctx.strokeStyle = `rgba(${clamp(st.col[0] + jit + (r() - 0.5) * 8)},${clamp(st.col[1] + jit + (r() - 0.5) * 8)},${clamp(st.col[2] + jit + (r() - 0.5) * 8)},${st.alpha * (0.6 + r() * 0.4)})`;
    const pt = (i) => { const f = i === 0 ? 0.55 : i === keep - 1 ? 0.35 : 1; return [P[i][0] + N[i][0] * off * f, P[i][1] + N[i][1] * off * f]; };
    ctx.beginPath();
    const a = pt(0); ctx.moveTo(a[0], a[1]);
    for (let i = 1; i < keep - 1; i++) { const b = pt(i), c = pt(i + 1); ctx.quadraticCurveTo(b[0], b[1], (b[0] + c[0]) / 2, (b[1] + c[1]) / 2); }
    const e = pt(keep - 1); ctx.lineTo(e[0], e[1]);
    ctx.stroke();
  }
}

function tablet(ctx, cx, cy, tw, th) {
  const x = cx - tw / 2, y = cy - th / 2, ear = th * 0.26;
  const pts = [[x, y], [x + tw, y], [x + tw, y + th * 0.28], [x + tw + ear, y + th * 0.06], [x + tw + ear, y + th * 0.94], [x + tw, y + th * 0.72], [x + tw, y + th], [x, y + th], [x, y + th * 0.72], [x - ear, y + th * 0.94], [x - ear, y + th * 0.06], [x, y + th * 0.28]];
  const path = () => { ctx.beginPath(); pts.forEach(([px, py], i) => (i ? ctx.lineTo(px, py) : ctx.moveTo(px, py))); ctx.closePath(); };
  ctx.save();
  ctx.shadowColor = 'rgba(20,10,4,.7)'; ctx.shadowBlur = 10; ctx.shadowOffsetY = 5;
  const g = ctx.createLinearGradient(0, y, 0, y + th);
  g.addColorStop(0, '#f1e6cf'); g.addColorStop(1, '#d9c7a2');
  path(); ctx.fillStyle = g; ctx.fill();
  ctx.restore();
  ctx.strokeStyle = '#7c5c3a'; ctx.lineWidth = 1.4; path(); ctx.stroke();
  ctx.strokeStyle = 'rgba(124,92,58,.7)'; ctx.lineWidth = 0.8;
  ctx.strokeRect(x + th * 0.07, y + th * 0.07, tw - th * 0.14, th - th * 0.14);
}

function sheet(ctx, x, y, sw, sh, rot) {
  ctx.save();
  ctx.translate(x + sw / 2, y + sh / 2); ctx.rotate(rot);
  const r = rng(77), pts = [];
  const edge = (x0, y0, x1, y1, n) => { for (let i = 0; i < n; i++) { const t = i / n; pts.push([x0 + (x1 - x0) * t + (r() - 0.5) * 2.2, y0 + (y1 - y0) * t + (r() - 0.5) * 2.2]); } };
  edge(-sw / 2, -sh / 2, sw / 2, -sh / 2, 30); edge(sw / 2, -sh / 2, sw / 2, sh / 2, 40); edge(sw / 2, sh / 2, -sw / 2, sh / 2, 30); edge(-sw / 2, sh / 2, -sw / 2, -sh / 2, 40);
  ctx.shadowColor = 'rgba(0,0,0,.5)'; ctx.shadowBlur = 9; ctx.shadowOffsetY = 4;
  const g = ctx.createRadialGradient(sw * 0.25, -sh * 0.2, sw * 0.05, sw * 0.1, 0, Math.max(sw, sh) * 1.05);
  g.addColorStop(0, '#e8d6ae'); g.addColorStop(0.55, '#cdb281'); g.addColorStop(1, '#7d6040');
  ctx.beginPath(); pts.forEach(([px, py], i) => (i ? ctx.lineTo(px, py) : ctx.moveTo(px, py))); ctx.closePath();
  ctx.fillStyle = g; ctx.fill();
  ctx.restore();
}

function shade(ctx, x0, y0, x1, y1, stops) {
  const g = ctx.createLinearGradient(x0, y0, x1, y1);
  stops.forEach(([o, c]) => g.addColorStop(o, c));
  return g;
}

function vignette(ctx, w, h, cx, cy, strength) {
  const v = ctx.createRadialGradient(w * cx, h * cy, Math.min(w, h) * 0.25, w * cx, h * cy, Math.max(w, h) * 0.72);
  v.addColorStop(0, 'rgba(20,10,4,0)'); v.addColorStop(1, `rgba(20,10,4,${strength})`);
  ctx.fillStyle = v; ctx.fillRect(0, 0, w, h);
}

export const DECOR = {
  athens(ctx, w, h) {
    const portrait = h > w;
    vignette(ctx, w, h, 0.5, 0.52, 0.8);
    ctx.fillStyle = shade(ctx, 0, h * 0.45, 0, h * 0.75, [[0, 'rgba(24,12,5,0)'], [0.5, 'rgba(24,12,5,.45)'], [1, 'rgba(24,12,5,0)']]);
    ctx.fillRect(0, h * 0.45, w, h * 0.3);
    const [cx, cy, tw, th] = portrait ? [0.5, 0.3, 0.74, 0.15] : [0.5, 0.32, 0.34, 0.25];
    tablet(ctx, w * cx, h * cy, w * tw, h * th);
    return { tablet: [cx - tw / 2, cy - th / 2, tw, th] };
  },
  chamber(ctx, w, h) {
    const portrait = h > w;
    if (portrait) {
      ctx.fillStyle = shade(ctx, 0, h * 0.35, 0, h, [[0, 'rgba(12,7,3,0)'], [0.4, 'rgba(12,7,3,.75)'], [1, 'rgba(12,7,3,.94)']]);
      ctx.fillRect(0, 0, w, h);
    } else {
      ctx.fillStyle = shade(ctx, 0, 0, w * 0.55, 0, [[0, 'rgba(12,7,3,.94)'], [0.6, 'rgba(12,7,3,.6)'], [1, 'rgba(12,7,3,0)']]);
      ctx.fillRect(0, 0, w, h);
    }
    vignette(ctx, w, h, portrait ? 0.5 : 0.62, portrait ? 0.3 : 0.48, 0.7);
    const [x, y, sw, sh, rot] = portrait ? [0.07, 0.5, 0.86, 0.42, -0.03] : [0.08, 0.23, 0.3, 0.54, -0.06];
    sheet(ctx, w * x, h * y, w * sw, h * sh, rot);
    return { sheet: [x, y, sw, sh], sheetRotation: rot };
  },
  hall(ctx, w, h) {
    ctx.fillStyle = 'rgba(14,8,4,.42)'; ctx.fillRect(0, 0, w, h);
    vignette(ctx, w, h, 0.5, 0.42, 0.92);
    return {};
  },
  angel(ctx, w, h) {
    const portrait = h > w;
    ctx.fillStyle = portrait
      ? shade(ctx, 0, h * 0.3, 0, h, [[0, 'rgba(12,7,3,0)'], [0.45, 'rgba(12,7,3,.8)'], [1, 'rgba(12,7,3,.95)']])
      : shade(ctx, w * 0.35, 0, w, 0, [[0, 'rgba(12,7,3,0)'], [0.45, 'rgba(12,7,3,.82)'], [1, 'rgba(12,7,3,.95)']]);
    ctx.fillRect(0, 0, w, h);
    vignette(ctx, w, h, 0.35, 0.45, 0.6);
    return {};
  },
  sky(ctx, w, h) {
    const glow = ctx.createRadialGradient(w * 0.5, h * 0.4, 0, w * 0.5, h * 0.4, Math.max(w, h) * 0.4);
    glow.addColorStop(0, 'rgba(250,244,230,.55)'); glow.addColorStop(1, 'rgba(250,244,230,0)');
    ctx.fillStyle = glow; ctx.fillRect(0, 0, w, h);
    vignette(ctx, w, h, 0.5, 0.45, 0.45);
    return {};
  },
};

const images = new Map();
function loadImage(src) {
  if (!images.has(src)) images.set(src, new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image); image.onerror = () => reject(new Error(`Could not load ${src}`));
    image.src = src;
  }));
  return images.get(src);
}

export class Painting {
  constructor(canvas, { src, decor, focus = [0.5, 0.5], portraitFocus, lite = false }) {
    Object.assign(this, { canvas, src, decor, focus, lite, portraitFocus: portraitFocus || focus });
    this.ctx = canvas.getContext('2d');
    this.p = 0; this.target = 0; this.drawn = 0; this.flat = []; this.rects = {};
  }

  async prepare() {
    const image = await loadImage(this.src);
    const cw = this.canvas.clientWidth, ch = this.canvas.clientHeight;
    const small = cw < 700;
    const dpr = Math.min(window.devicePixelRatio || 1, small ? 2 : 1.5);
    this.canvas.width = Math.round(cw * dpr); this.canvas.height = Math.round(ch * dpr);
    const w = this.lite ? 200 : small ? 440 : 680, h = Math.round((w * ch) / cw);
    const work = document.createElement('canvas'); work.width = w; work.height = h;
    const wctx = work.getContext('2d', { willReadFrequently: true });
    const [fx, fy] = h > w ? this.portraitFocus : this.focus;
    const scale = Math.max(w / image.width, h / image.height);
    wctx.drawImage(image, (w - image.width * scale) * fx, (h - image.height * scale) * fy, image.width * scale, image.height * scale);
    const raw = wctx.getImageData(0, 0, w, h).data;
    this.rects = DECOR[this.decor]?.(wctx, w, h) || {};
    const data = wctx.getImageData(0, 0, w, h).data;
    const src = new Float32Array(w * h * 3);
    for (let i = 0; i < w * h; i++) { src[i * 3] = data[i * 4]; src[i * 3 + 1] = data[i * 4 + 1]; src[i * 3 + 2] = data[i * 4 + 2]; }
    const stages = planStrokes(src, raw, w, h, { density: this.lite ? 0.05 : small ? 0.55 : 1 });
    this.flat = stages.flat();
    this.bounds = []; let acc = 0;
    for (const list of stages) { this.bounds.push([acc, acc + list.length]); acc += list.length; }
    this.scale = this.canvas.width / w;
    this.ctx.lineCap = 'round'; this.ctx.lineJoin = 'round';
    this.ctx.fillStyle = '#d9cbab'; this.ctx.fillRect(0, 0, this.canvas.width, this.canvas.height);
    this.drawn = 0;
    this.setProgress(this.p, true);
    this.ready = true;
    return this.rects;
  }

  setProgress(p, force = false) {
    p = force ? p : Math.max(this.p, Math.min(1, p));
    this.p = p;
    const { index, fraction } = stageAt(p);
    if (this.bounds) {
      const [a, b] = this.bounds[index];
      this.target = p >= 1 ? this.flat.length : Math.round(a + (b - a) * fraction);
    }
    return index;
  }

  paint(ms = 10) {
    if (!this.ready) return;
    const deadline = performance.now() + ms;
    while (this.drawn < this.target) {
      drawStroke(this.ctx, this.flat[this.drawn++], this.scale);
      if ((this.drawn & 15) === 0 && performance.now() > deadline) break;
    }
  }

  get lag() { return this.target - this.drawn; }
  get caughtUp() { return this.ready && this.drawn >= this.target; }
}
