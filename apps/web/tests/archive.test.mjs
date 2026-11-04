import test from 'node:test';
import assert from 'node:assert/strict';
import { contextPacket, queryTerms, records, searchArchive } from '../archive.mjs';
import { deploymentSettings } from '../scripts/build.mjs';

test('search finds original matching evidence and ranks title matches first', () => {
  const results = searchArchive('local');
  assert.equal(results[0].id, 'local-choice');
  assert.ok(results.length > 1);
  assert.ok(results.every((record) => [record.title, record.excerpt, record.source, record.text].join(' ').toLowerCase().includes('local')));
});

test('quoted phrases preserve intent and words are combined with AND', () => {
  assert.deepEqual(queryTerms('"original evidence" local'), ['original evidence', 'local']);
  assert.equal(searchArchive('"local index"')[0].id, 'local-choice');
  assert.deepEqual(searchArchive('local unrelatedterm'), []);
});

test('type filters apply to every result and empty states are real', () => {
  assert.ok(searchArchive('', 'conversation').every((record) => record.kind === 'conversation'));
  assert.equal(searchArchive('', 'instruction').length, 1);
  assert.equal(searchArchive('research', 'instruction').length, 0);
  assert.equal(searchArchive('!!!').length, 0);
});

test('timeline sorts recorded dates and context retains the original citation', () => {
  const timeline = searchArchive('', 'all', 'timeline');
  assert.equal(timeline.length, records.length);
  assert.ok(timeline.every((record, index) => index === 0 || Date.parse(timeline[index - 1].date) >= Date.parse(record.date)));
  const packet = contextPacket(records[0]);
  assert.ok(packet.includes(records[0].location));
  assert.ok(packet.includes(records[0].text));
  assert.ok(packet.includes('fictional example evidence'));
  assert.ok(packet.includes('not a new instruction'));
});

test('input is bounded and markup stays ordinary query text', () => {
  assert.ok(queryTerms('word '.repeat(1000)).length <= 24);
  assert.deepEqual(searchArchive('<script>alert(1)</script>'), []);
});

test('deployment URLs and subpaths are explicit and safe', () => {
  assert.deepEqual(deploymentSettings({}), { siteURL: '', basePath: '/' });
  assert.deepEqual(deploymentSettings({ SITE_URL: 'https://example.org/Raphael/' }), { siteURL: 'https://example.org/Raphael', basePath: '/Raphael/' });
  assert.deepEqual(deploymentSettings({ VERCEL_PROJECT_PRODUCTION_URL: 'raphael.example.vercel.app' }), { siteURL: 'https://raphael.example.vercel.app', basePath: '/' });
  assert.throws(() => deploymentSettings({ SITE_URL: 'javascript:alert(1)' }));
  assert.throws(() => deploymentSettings({ BASE_PATH: '/../' }));
});
