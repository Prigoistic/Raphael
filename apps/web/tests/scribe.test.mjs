import test from 'node:test';
import assert from 'node:assert/strict';
import { layoutLines, parseStrokeFont, smooth } from '../scribe.mjs';
import { RAPHAEL_STROKES } from '../pen.mjs';

const svg = `<svg><defs><font id="T" horiz-adv-x="300">
<font-face font-family="T" units-per-em="1000" ascent="800" descent="-200"/>
<glyph unicode=" " glyph-name="space" horiz-adv-x="250" />
<glyph unicode="&#x22;" glyph-name="quotedbl" horiz-adv-x="302" d="M 94.5 548 L 78.8 403 M 233 548 L 211 400" />
<glyph unicode="&amp;" horiz-adv-x="410" d="M 10 0 L 20 30 L 40 10" />
<glyph unicode="o" d="M 0 0 L 10 10" />
</font></defs></svg>`;

test('stroke fonts parse glyph advances, entities and separate pen strokes', () => {
  const font = parseStrokeFont(svg);
  assert.equal(font.em, 1000);
  assert.equal(font.glyphs.get(' ').adv, 250);
  assert.equal(font.glyphs.get(' ').strokes.length, 0);
  const quote = font.glyphs.get('"');
  assert.equal(quote.adv, 302);
  assert.deepEqual(quote.strokes, [[[94.5, 548], [78.8, 403]], [[233, 548], [211, 400]]]);
  assert.equal(font.glyphs.get('&').strokes[0].length, 3);
  assert.equal(font.glyphs.get('o').adv, 300);
});

test('smoothing keeps the pen path endpoints and adds intermediate points', () => {
  const pts = [[0, 0], [10, 0], [10, 10], [20, 10]];
  const out = smooth(pts, 1);
  assert.deepEqual(out[0], [0, 0]);
  assert.deepEqual(out.at(-1), [20, 10]);
  assert.ok(out.length > pts.length * 4);
  assert.equal(smooth([[3, 4]], 1).length, 2);
});

test('lines wrap at the available width without empty lines', () => {
  assert.deepEqual(layoutLines([50, 50, 50], 120, 10), [[0, 1], [2]]);
  assert.deepEqual(layoutLines([200, 30], 120, 10), [[0], [1]]);
  assert.deepEqual(layoutLines([], 120, 10), []);
});

test('the Raphael logotype is a sequence of pen strokes', () => {
  assert.ok(RAPHAEL_STROKES.length >= 12);
  assert.ok(RAPHAEL_STROKES.every((d) => /^M\s?\d/.test(d)));
});
