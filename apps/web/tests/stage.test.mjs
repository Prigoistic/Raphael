import test from 'node:test';
import assert from 'node:assert/strict';
import { entrySection, startStage } from '../stage.mjs';

function withStage(hash, check, { empty = false } = {}) {
  const names = ['document', 'location', 'matchMedia', 'history', 'addEventListener', 'removeEventListener', 'scrollTo', 'scrollY', 'requestAnimationFrame', 'fetch'];
  const previous = new Map(names.map((name) => [name, Object.getOwnPropertyDescriptor(globalThis, name)]));
  const classes = new Set();
  const listeners = new Map();
  const jumps = [];
  const scene = {
    dataset: { mode: 'time', src: 'example.jpg' }, closest: () => null,
    querySelector: (selector) => selector === 'canvas.paint' ? { getContext: () => ({}) } : null,
    querySelectorAll: () => [],
  };
  Object.assign(globalThis, {
    document: { documentElement: { classList: { add: (...values) => values.forEach((v) => classes.add(v)), remove: (value) => classes.delete(value) } }, getElementById: (id) => ({ scrollIntoView: (options) => jumps.push({ id, options }) }), querySelectorAll: () => empty ? [] : [scene], addEventListener: (name, handler) => listeners.set(name, handler) },
    location: { hash }, matchMedia: () => ({ matches: false }), history: {},
    addEventListener: () => {}, removeEventListener: () => {}, scrollY: 1200,
    scrollTo: (_, y) => { globalThis.scrollY = y; }, requestAnimationFrame: () => 0,
    fetch: async () => ({ text: async () => '<svg></svg>' }),
  });
  let stage;
  try { stage = startStage(); check({ classes, listeners, jumps, stage }); }
  finally {
    stage?.release();
    for (const [name, descriptor] of previous) {
      if (descriptor) Object.defineProperty(globalThis, name, descriptor);
      else delete globalThis[name];
    }
  }
}

test('fresh direct section links preserve their scroll position and skip the opening hold', () => {
  for (const hash of ['#preview', '#sources', '#questions', '#narratio', '#close']) withStage(hash, ({ classes, jumps }) => {
    assert.deepEqual(jumps, [{ id: hash.slice(1), options: { behavior: 'instant', block: 'start' } }]);
    assert.equal(globalThis.scrollY, 1200);
    assert.equal(classes.has('held'), false);
  });
  assert.equal(entrySection('#%70review'), 'preview');
  assert.equal(entrySection('#%broken'), null);
  assert.equal(entrySection('#still'), null);
});

test('the opening still animates, but explicit preview navigation releases its scroll hold', () => {
  withStage('', ({ classes, listeners }) => {
    assert.equal(globalThis.scrollY, 0);
    assert.equal(classes.has('held'), true);
    listeners.get('click')({ target: { closest: () => ({}) } });
    assert.equal(classes.has('held'), false);
  });
});

test('choosing still artwork releases a hold and prevents later animation holds', () => {
  withStage('', ({ classes, stage }) => {
    stage.hold();
    assert.equal(classes.has('held'), true);
    stage.finish();
    assert.equal(stage.isInstant(), true);
    assert.equal(classes.has('still-art'), true);
    assert.equal(classes.has('held'), false);
    assert.equal(stage.hold(), false);
    assert.equal(classes.has('held'), false);
  }, { empty: true });
});
