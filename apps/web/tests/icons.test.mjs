import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { agents, projects } from '../projects.mjs';

const source = path => readFile(new URL('../' + path, import.meta.url), 'utf8');

test('each sample session has a known reviewer and only transcript readers are indexed', () => {
  for (const { mobileAgent } of projects) assert.ok(agents[mobileAgent]?.name);
  assert.deepEqual(Object.values(agents).filter(agent => agent.indexed).map(agent => agent.process).sort(),
    ['claude', 'codex']);
});

test('each terminal agent has a self-contained mark and the interface symbols resolve', async () => {
  const css = await source('valley.css');
  for (const id of Object.keys(agents)) {
    const url = 'assets/' + id + '.svg';
    assert.ok(css.includes('url(' + url + ')'), id);
    const svg = await source('public/' + url);
    assert.match(svg, /<svg\b[^>]*viewBox=/);
    assert.doesNotMatch(svg, /<script|<foreignObject|\son\w+=|href=["'](?!#)|url\((?!#)/i);
  }
  const html = await source('index.html');
  const ids = new Set(Array.from(html.matchAll(/\bid="([^"]+)"/g), match => match[1]));
  for (const [, id] of html.matchAll(/<use href="#([^"]+)"/g)) assert.ok(ids.has(id), id);
});
