import { animate, nibOutline } from './scribe.mjs';

export const RAPHAEL_STROKES = [
  'M44 40 C 54 26, 64 20, 70 26 C 70 80, 64 150, 54 202',
  'M66 30 C 116 6, 170 26, 160 70 C 152 104, 108 114, 70 108',
  'M82 110 C 104 126, 120 162, 132 188 C 140 204, 156 206, 172 194',
  'M246 104 C 224 86, 190 94, 186 138 C 183 178, 210 206, 236 178 C 244 166, 248 140, 250 96',
  'M250 96 C 247 140, 244 186, 256 201 C 262 208, 276 201, 286 188',
  'M290 112 C 300 98, 310 92, 318 96 C 316 160, 312 230, 304 284',
  'M316 124 C 336 94, 378 90, 384 132 C 390 176, 356 210, 318 192',
  'M392 40 C 406 20, 426 14, 428 30 C 426 90, 420 150, 412 202',
  'M420 140 C 434 106, 458 90, 474 100 C 486 110, 480 160, 478 186 C 477 202, 490 208, 506 194',
  'M574 104 C 552 86, 518 94, 514 138 C 511 178, 538 206, 564 178 C 572 166, 576 140, 578 96',
  'M578 96 C 575 140, 572 186, 584 201 C 590 208, 604 201, 614 188',
  'M624 160 C 652 156, 682 140, 678 112 C 674 92, 642 92, 630 120 C 618 150, 628 196, 660 200 C 676 202, 688 194, 696 184',
  'M708 38 C 720 22, 734 16, 736 24 C 732 80, 726 150, 728 188 C 730 206, 750 206, 770 188',
];

export class Pen {
  constructor(canvas, { strokes = RAPHAEL_STROKES, box = [30, 10, 790, 290], slant = 0.18, nib = 15, angle = 38, ink = '#22140a', speed = 1050 } = {}) {
    Object.assign(this, { canvas, strokes, box, slant, nib, angle, ink, speed });
    this.ctx = canvas.getContext('2d');
    this.started = false;
  }

  layout() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const cw = this.canvas.clientWidth, ch = this.canvas.clientHeight;
    this.canvas.width = Math.round(cw * dpr); this.canvas.height = Math.round(ch * dpr);
    const [bx, by] = this.box, bw = this.box[2] - bx, bh = this.box[3] - by;
    const k = Math.min(cw / bw, ch / bh) * dpr;
    const ox = (this.canvas.width - bw * k) / 2 - bx * k, oy = (this.canvas.height - bh * k) / 2 - by * k;
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('style', 'position:absolute;left:-9999px;width:10px;height:10px;visibility:hidden');
    document.body.appendChild(svg);
    this.paths = this.strokes.map((d) => {
      const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
      p.setAttribute('d', d); svg.appendChild(p);
      const L = p.getTotalLength(), pts = [];
      for (let s = 0; s <= L; s += 1.2) {
        const q = p.getPointAtLength(s);
        pts.push([(q.x - (q.y - 200) * this.slant) * k + ox, q.y * k + oy]);
      }
      return { L, pts };
    });
    svg.remove();
    const a = (this.angle * Math.PI) / 180;
    this.k = k;
    this.n = [(Math.cos(a) * this.nib * k) / 2, (-Math.sin(a) * this.nib * k) / 2];
    let t = 0;
    this.timeline = this.paths.map((p) => { const dur = (p.L / this.speed) * 1000; const seg = { start: t, dur }; t += dur + 70; return seg; });
    this.total = t;
  }

  drawTo(ms) {
    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.canvas.width, this.canvas.height);
    ctx.fillStyle = this.ink; ctx.strokeStyle = this.ink; ctx.lineWidth = Math.max(1, this.k * 1.1); ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    this.paths.forEach((p, i) => {
      const { start, dur } = this.timeline[i];
      const t = Math.min(1, Math.max(0, (ms - start) / dur));
      if (t <= 0) return;
      const e = t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
      nibOutline(ctx, p.pts.slice(0, Math.max(1, Math.floor(e * (p.pts.length - 1))) + 1), this.n);
    });
  }

  write({ instant = false, clock = () => performance.now(), onDone } = {}) {
    if (this.started) return;
    this.started = true;
    this.layout();
    if (instant) { this.drawTo(Infinity); onDone?.(); return; }
    animate({ total: this.total, draw: (ms) => this.drawTo(ms), clock, onDone });
  }

  redraw() {
    if (!this.started) return;
    this.layout();
    this.drawTo(Infinity);
  }
}
