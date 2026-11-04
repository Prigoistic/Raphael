import test from 'node:test';
import assert from 'node:assert/strict';
import { STAGES, blur, gradient, planStrokes, rng, stageAt } from '../painter.mjs';

function image(w, h, fill) {
  const rgb = new Float32Array(w * h * 3);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) rgb.set(fill(x, y), (y * w + x) * 3);
  return rgb;
}

test('random sequences are deterministic per seed and within [0, 1)', () => {
  const a = rng(42), b = rng(42), c = rng(7);
  const sa = Array.from({ length: 20 }, a), sb = Array.from({ length: 20 }, b), sc = Array.from({ length: 20 }, c);
  assert.deepEqual(sa, sb);
  assert.notDeepEqual(sa, sc);
  assert.ok(sa.every((v) => v >= 0 && v < 1));
});

test('blur keeps a flat image flat and spreads a single bright pixel', () => {
  const flat = blur(image(16, 12, () => [100, 100, 100]), 16, 12, 2);
  assert.ok(flat.every((v) => Math.abs(v - 100) < 1e-3));
  const dot = blur(image(15, 15, (x, y) => (x === 7 && y === 7 ? [255, 255, 255] : [0, 0, 0])), 15, 15, 1);
  const at = (x, y) => dot[(y * 15 + x) * 3];
  assert.ok(at(7, 7) < 255 && at(7, 7) > 0);
  assert.ok(at(8, 7) > 0 && at(7, 8) > 0);
  assert.equal(at(0, 0), 0);
});

test('gradient points along increasing luminance', () => {
  const w = 10, h = 10, L = new Float32Array(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) L[y * w + x] = x * 10;
  const [gx, gy] = gradient(L, w, h, 5, 5);
  assert.ok(gx > 0);
  assert.equal(gy, 0);
});

test('progress maps onto the five workshop stages in order', () => {
  assert.ok(Math.abs(STAGES.reduce((a, s) => a + s.w, 0) - 1) < 1e-9);
  assert.deepEqual(STAGES.map((s) => s.name), ['Imprimatura', 'Sinopia', 'Abbozzo', 'Pittura', 'Velatura']);
  assert.equal(stageAt(0).index, 0);
  assert.equal(stageAt(0.05).index, 0);
  assert.equal(stageAt(0.3).index, 2);
  assert.equal(stageAt(0.99).index, 4);
  assert.deepEqual(stageAt(1), { index: 4, fraction: 1 });
  assert.ok(stageAt(0.3).fraction > 0 && stageAt(0.3).fraction < 1);
});

test('stroke planning fills every painting stage deterministically', () => {
  const w = 64, h = 40;
  const src = image(w, h, (x, y) => (x > 20 && x < 40 && y > 10 && y < 30 ? [30, 20, 15] : [200 - x, 150, 90 + y]));
  const first = planStrokes(src, null, w, h, { seed: 9 });
  const second = planStrokes(src, null, w, h, { seed: 9 });
  assert.equal(first.length, 5);
  for (const stage of [0, 1, 2, 3]) assert.ok(first[stage].length > 0, `stage ${stage} has strokes`);
  assert.equal(first[4].length, 0);
  assert.deepEqual(first.map((list) => list.length), second.map((list) => list.length));
  assert.deepEqual(first[3][0], second[3][0]);
  assert.ok(first[2].every((s) => s.pts.length >= 2 && s.col.length === 3 && s.R > 0));
});
