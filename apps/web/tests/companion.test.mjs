import { test } from 'node:test';
import assert from 'node:assert/strict';
import { projects, projectTile, sessionRows } from '../projects.mjs';

test('Spaces use the native path hash, palette and mirrored five-column glyphs', () => {
  assert.deepEqual(projects.map(project => projectTile(project).color), ['#d0784c','#5a86c8','#3c9c97']);
  const relay = projectTile(projects[1]).rows.map(row => row.map(Number).join(''));
  assert.deepEqual(relay, ['11011','10001','10101','11111','00000']);
  for (const item of projects) {
    const {rows} = projectTile(item);
    assert.equal(rows.length, 5);
    for (const row of rows) {
      assert.equal(row.length, 5);
      assert.deepEqual(row, [...row].reverse());
    }
  }
});

test('the Agents list groups running and completed work and filters by Space', () => {
  const [atlas, relay, orbit] = projects;
  assert.deepEqual(sessionRows(null, new Set()).map(row => row.status), ['Needs you','Working','Done']);
  const checked = new Set([relay]);
  assert.deepEqual(sessionRows(relay, checked).map(row => [row.item.name,row.status]), [['Relay','Done']]);
  assert.deepEqual(sessionRows(null, checked).map(row => row.item), [atlas,relay,orbit]);
  assert.equal(relay.status,'Working');
});
