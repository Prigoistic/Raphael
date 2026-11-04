import test from 'node:test';
import assert from 'node:assert/strict';
import { records, contextPacket } from '../archive.mjs';
import { PreviewState, conversationMessages } from '../preview-state.mjs';

test('initial workspace shows recent records and the starting guide without exposing a source', () => {
  const state = new PreviewState();
  assert.equal(state.kind, 'all'); assert.equal(state.query, ''); assert.equal(state.selection, null);
  assert.equal(state.results.length, records.length);
});

test('type and source filters narrow the same query and preserve the display mode', () => {
  const state = new PreviewState(); state.update({ query: 'local', view: 'timeline' });
  state.update({ kind: 'conversation', source: 'Claude' });
  assert.ok(state.results.length); assert.ok(state.results.every(record => record.kind === 'conversation' && record.source === 'Claude'));
  state.update({ query: 'context' }); state.update({ kind: 'all' });
  assert.equal(state.query, 'context'); assert.equal(state.source, 'Claude'); assert.equal(state.view, 'timeline');
});

test('Memories & notes includes both memory and notes files, with no separate note destination', () => {
  const state = new PreviewState(); state.update({ kind: 'memory' });
  assert.equal(state.results.length, 2);
  assert.deepEqual(new Set(state.results.map(record => record.id)), new Set(['shared-context', 'research-note']));
});

test('filtering cannot leave a hidden source selected and empty state disables evidence selection', () => {
  const state = new PreviewState(); state.select('source-rule'); state.update({ kind: 'conversation' });
  assert.equal(state.selection.kind, 'conversation');
  state.update({ query: 'no-matches-71892' }); assert.equal(state.selection, null); assert.equal(state.results.length, 0);
});

test('quick search opens its conversation in Everything while retaining its query', () => {
  const state = new PreviewState(); state.update({ kind: 'instruction', source: 'CLAUDE.md', query: 'original' });
  state.reveal(records.find(record => record.id === 'local-choice'), 'local');
  assert.equal(state.kind, 'all'); assert.equal(state.source, 'All sources'); assert.equal(state.query, 'local');
  assert.equal(state.selection.id, 'local-choice');
});

test('conversation reader preserves original messages and identifies the original speaker roles', () => {
  const source = records.find(record => record.id === 'local-choice');
  const messages = conversationMessages(source);
  assert.deepEqual(messages.map(message => message.role), ['You', 'Agent']);
  assert.ok(messages.every(message => source.text.includes(message.text)));
  assert.ok(contextPacket(source).includes(source.text));
});

test('Cursor title-only results never produce message evidence or a copy packet', () => {
  const source = records.find(record => record.metadataOnly);
  assert.deepEqual(conversationMessages(source), []);
  assert.throws(() => contextPacket(source), /transcript unavailable/);
});

test('quick keyboard selection stays within the eight visible records', () => {
  const state = new PreviewState(); state.move(1); assert.equal(state.selection.id, state.results[0].id);
  state.move(100); assert.equal(state.selection.id, state.results.at(-1).id);
  state.move(-100); assert.equal(state.selection.id, state.results[0].id);
});
