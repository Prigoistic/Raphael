import { cp, mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { createStaticServer } from '../../../apps/web/scripts/serve.mjs';

const here = fileURLToPath(new URL('.', import.meta.url));
process.chdir(here);
await mkdir('dist', {recursive:true});
for (const item of ['assets', 'index.html', 'styles.css', 'site.mjs','bloom.mjs']) {
  await cp(item, 'dist/' + item, {recursive:true});
}
const template = await readFile('page.html','utf8');
const scenes = {
  garden: `<div class="botanical"><svg id="bloom" viewBox="0 0 700 590" aria-hidden="true"></svg>
    <button class="replay" type="button"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 4v6h6M4 10a8.5 8.5 0 1 1 1 7"/></svg>Replay bloom</button></div>`,
  court: `<figure class="night"><img src="assets/court.webp" fetchpriority="high" alt="An ink drawing of a Roman courtyard seen through bright leaves.">
    <div class="snippet"><div><i class="agent claude"></i>Claude Code <small>Yesterday</small></div>
    <p>“Keep the last two backups.”</p>
    <div><i class="agent codex"></i>Codex <small>Today</small></div>
    <p>I’ll keep both copies, as we decided.</p></div></figure>`
};
for (const [id, scene] of Object.entries(scenes)) {
  await writeFile('dist/'+id+'.html', template.replaceAll('{{id}}', id).replace('{{scene}}', scene));
}
// Keep the selected design on the original review URL with the current web build.
const site = '../../../apps/web/dist';
for (const item of ['assets', 'valley.css', 'desktop.css', 'desktop.mjs', 'memory-graph.mjs', 'valley.mjs', 'flowers.mjs', 'projects.mjs']) {
  await cp(site + '/' + item, 'dist/' + item, {recursive:true});
}
await cp(site + '/index.html', 'dist/valley.html');
if (process.argv.includes('--serve')) {
  const port = Number(process.env.PORT || 4784);
  createStaticServer('dist').listen(port, '127.0.0.1', () => console.log('http://127.0.0.1:' + port));
}
