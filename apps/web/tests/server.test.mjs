import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdir, mkdtemp, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { once } from 'node:events';
import { createStaticServer } from '../scripts/serve.mjs';

test('static server serves the site, returns a real 404, and contains paths', async () => {
  const temporary = await mkdtemp(join(tmpdir(), 'raphael-server-test-'));
  const root = join(temporary, 'site');
  await mkdir(root);
  await writeFile(join(root, 'index.html'), '<h1>Raphael</h1>');
  await writeFile(join(root, '404.html'), '<h1>Return to Raphael</h1>');
  await writeFile(join(temporary, 'outside.txt'), 'Must stay outside');
  await symlink(join(temporary, 'outside.txt'), join(root, 'escape.txt'));
  const server = createStaticServer(root);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    const home = await fetch(base);
    assert.equal(home.status, 200);
    assert.match(home.headers.get('content-type'), /text\/html/);
    assert.match(await home.text(), /Raphael/);
    const missing = await fetch(`${base}/missing/deep`);
    assert.equal(missing.status, 404);
    assert.match(await missing.text(), /Return to Raphael/);
    assert.equal((await fetch(`${base}/%2e%2e%2foutside.txt`)).status, 403);
    assert.equal((await fetch(`${base}/escape.txt`)).status, 403);
    assert.equal((await fetch(base, { method: 'POST' })).status, 405);
    const head = await fetch(base, { method: 'HEAD' });
    assert.equal(head.status, 200);
    assert.equal(await head.text(), '');
  } finally {
    server.closeAllConnections();
    await new Promise((done) => server.close(done));
    await rm(temporary, { recursive: true });
  }
});
