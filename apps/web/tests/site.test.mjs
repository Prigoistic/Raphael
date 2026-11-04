import test from 'node:test';
import assert from 'node:assert/strict';
import { chapterAt } from '../site.mjs';

test('the source catalogue has its own active chapter inside the long workspace', () => {
  const chapters = [
    { id: 'home', top: -3600 }, { id: 'narratio', top: -2900 },
    { id: 'preview', top: -1400 }, { id: 'sources', top: 110 },
    { id: 'questions', top: 1500 },
  ];
  assert.equal(chapterAt(chapters, 144), 'sources');
  assert.equal(chapterAt(chapters.map(chapter => ({ ...chapter, top: chapter.top + 200 })), 144), 'preview');
});

test('direct jumps and reverse scrolling follow visible chapters rather than URL history', () => {
  assert.equal(chapterAt([{ id: 'home', top: -6000 }, { id: 'close', top: 100 }], 144), 'close');
  assert.equal(chapterAt([{ id: 'home', top: 0 }, { id: 'preview', top: 1800 }], 144), 'home');
  assert.equal(chapterAt([], 144), 'home');
});
