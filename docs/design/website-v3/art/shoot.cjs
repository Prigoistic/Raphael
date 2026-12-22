const {chromium}=require('playwright-core'),http=require('http'),fs=require('fs'),path=require('path');
const [m,s,out,t]=process.argv.slice(2);const [w,h]=s.split('x').map(Number);
const srv=http.createServer((q,r)=>{const f=path.join(__dirname,decodeURIComponent(q.url.split('?')[0]));fs.readFile(f,(e,d)=>{r.writeHead(e?404:200,{'content-type':f.endsWith('.js')?'text/javascript':'text/html'});r.end(d)})}).listen(0,'127.0.0.1',async()=>{
const b=await chromium.launch({executablePath:'/Applications/Brave Browser.app/Contents/MacOS/Brave Browser',headless:true,args:['--use-angle=metal','--ignore-gpu-blocklist','--enable-gpu']});
const p=await b.newPage({viewport:{width:w,height:h}});p.on('console',c=>['error','warning'].includes(c.type())&&console.log(c.text().slice(0,900)));p.on('pageerror',e=>console.log(e.message));const t0=Date.now();
await p.goto(`http://127.0.0.1:${srv.address().port}/page.html?m=${m}&s=${s}&t=${t||''}&l=${w>1700?1.05:.8}`);await p.waitForFunction('window.done',null,{timeout:80000});
const d=await p.evaluate(()=>document.querySelector('canvas')?.toDataURL('image/webp',.87));if(d)fs.writeFileSync(out,Buffer.from(d.split(',')[1],'base64'));console.log(out,Date.now()-t0,'ms');await b.close();srv.close()});
