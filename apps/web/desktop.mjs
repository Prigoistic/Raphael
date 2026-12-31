import { projects, agents, patchLines, sessionRows } from './projects.mjs';
import { reviewerFor, layers, memoryGraph, visibleGraph, related, replay, tokenBreakdown } from './memory-graph.mjs';

const icon = key => `<svg class="icon" aria-hidden="true"><use href="#${key}"/></svg>`;
const wing = '<svg class="mini-wing" aria-hidden="true"><use href="#small-wing"/></svg>';
const logo = id => `<i class="agent ${id}" aria-hidden="true"></i>`;
const short = n => n<1000 ? n : (n/1000).toFixed(1)+'k';
const pressed = on => on===undefined ? '' : `aria-pressed="${on}"`;
const stats = '<code class="delta"><em>+1</em> <em>−1</em></code>';
const button = (action,label,on,title='') =>
  `<button data-do="${action}" ${pressed(on)} ${title ? `title="${title}" aria-label="${title}"` : ''}>${label}</button>`;
const tool = (action,key,title) => button(action,icon(key),undefined,title);
const choices = (id,values,active) => `<div class="segments">${values.map(v=>button(id+':'+v,v,v===active)).join('')}</div>`;
const age = n => n===0?'Today':n===1?'Yesterday':n+' days ago';
const fileKey = (item,id) => id==='global'?'global':item.name+'/'+id;
const narrow = () => matchMedia('(max-width: 960px)').matches;

function initial(passed) {
  return {
    item:projects[0], filter:null, page:'Overview', pane:'review', overlay:'',
    budget:'1k', days:'30 days', hidden:new Set(), selected:'', note:'decision',
    drafts:new Map(), saved:new Map(), passed, positions:new Map(), scanned:false,
    collapsed:false, drawer:false, moss:false, diff:false, folded:false, savings:false
  };
}

function estimates(state) {
  const {budget} = state;
  const data = tokenBreakdown(budget);
  const bars = [['Every search',data.full],['Once per session',data.once],['Raphael replies',data.reply]];
  return `<div class="estimates">
    <div class="estimate-body">
      <div class="line">Reply budget ${choices('budget',Object.keys(replay.budgets),budget)}</div>
      <div class="total"><strong>${data.reply.toLocaleString('en-US')}</strong>reply tokens</div>
      <div class="totals"><span><code>${replay.searches}</code>searches</span>
      <span><code>${replay.sessions}</code>sessions</span><span><code>${data.citations}</code>citations</span></div>
      <div class="ledger"><div>Replay comparison <span>tokens</span></div>
        ${bars.map(([name,n])=>`<div><span>${name}</span><code>${n.toLocaleString('en-US')}</code>
          <i><b style="width:${100*n/data.full}%"></b></i></div>`).join('')}
      </div>
      <div class="math">${data.shorter} of ${replay.searches} searches returned fewer tokens than the full records.</div>
      <div class="explain">Replay across all projects · o200k_base</div>
      <div class="math">${data.perSearch.percent}% ${data.perSearch.direction} tokens than reading every citation. ${data.perSession.percent}% ${data.perSession.direction} than reading each record once per session.</div>
    </div>
    <div class="line strip">3 projects · scan ${state.scanned?'on':'off'} ${button('page:Index','Index…')}</div>
  </div>`;
}

function graphView(state,graph,tile) {
  const {nodes,within,edges}=graph;
  const node = id=>nodes.find(n=>n.id===id);
  const filters = Object.entries(layers).map(([kind,name])=>{
    const count = within.filter(n=>n.kind===kind).length;
    const label = `<i class="shape ${kind}"></i><span>${name}</span><small>${count}</small>`;
    return button('layer:'+kind,label,!state.hidden.has(kind),name+' · '+count);
  }).join('');
  const lines = edges.map(({from,to,type})=>`<line data-a="${from}" data-b="${to}" class="${type}"
    x1="${node(from).x}%" y1="${node(from).y}%" x2="${node(to).x}%" y2="${node(to).y}%"/>`).join('');
  const markers = nodes.map(({id,x,y,label,kind})=>{
    const title = kind+' · '+label;
    const face = kind==='project'?tile(state.item)+`<span>${label}<small>this Mac</small></span>`:
      kind==='agent'?logo(id):`<i class="shape ${kind}"></i><span>${label}</span>`;
    return `<button class="vertex ${kind}" data-node="${id}" data-do="node:${id}" title="${title}" aria-label="${title}"
      style="left:${x}%;top:${y}%" ${pressed(id===state.selected)}>${face}</button>`;
  }).join('');
  return `<div class="network">
    <div class="filters"><div>${filters}</div>${choices('days',['7 days','30 days','All'],state.days)}</div>
    <div class="plot" role="group" aria-label="${state.item.name} memory graph">
      <svg aria-hidden="true" width="100%" height="100%">${lines}</svg>${markers}
    </div>
    <div class="line strip legend"><span>touched</span><span>recorded</span><span>given by memory</span>
      <small>${nodes.length} of ${within.length} nodes</small>${button('tidy','Tidy',undefined,'Reset graph layout')}</div>
  </div>`;
}

function highlight(plot,id) {
  const lit = new Set([id]);
  for (const line of plot.querySelectorAll('line')) {
    const {a,b}=line.dataset;
    const active = a===id || b===id;
    if (active) { lit.add(a); lit.add(b); }
    line.classList.toggle('linked',active);
  }
  plot.classList.toggle('highlight',Boolean(id));
  for (const mark of plot.querySelectorAll('.vertex')) mark.classList.toggle('linked',lit.has(mark.dataset.node));
}

function wirePlot(plot,state,graph) {
  const focus = id => highlight(plot,id || state.selected);
  focus();
  for (const mark of plot.querySelectorAll('.vertex')) {
    const id=mark.dataset.node;
    mark.onfocus = mark.onpointerenter = ()=>focus(id);
    mark.onblur = mark.onpointerleave = ()=>focus();
    mark.onkeydown = event=>{
      if (!event.key.startsWith('Arrow')) return;
      event.preventDefault();
      const axis = ['ArrowLeft','ArrowRight'].includes(event.key)?'x':'y';
      const sign = ['ArrowLeft','ArrowUp'].includes(event.key)?-1:1;
      const here = graph.nodes.find(n=>n.id===id);
      function score(n) {
        const dx=n.x-here.x, dy=n.y-here.y;
        const forward = sign*(n[axis]-here[axis]);
        return forward<=0 ? Infinity : (dx*dx+dy*dy)/forward;
      }
      const next = graph.nodes.filter(n=>isFinite(score(n))).sort((a,b)=>score(a)-score(b))[0];
      if (next) plot.querySelector(`[data-node="${next.id}"]`).focus({preventScroll:true});
    };
    mark.onpointerdown = event=>{
      if (event.button!==0) return;
      const bounds=plot.getBoundingClientRect();
      const point=graph.nodes.find(n=>n.id===id);
      const {x,y}=point;
      let moved=false;
      mark.setPointerCapture(event.pointerId);
      mark.onpointermove = e=>{
        const dx=e.clientX-event.clientX, dy=e.clientY-event.clientY;
        if (!moved && Math.hypot(dx,dy)<5) return;
        moved=true;
        point.x=Math.min(94,Math.max(6,x+dx*100/bounds.width));
        point.y=Math.min(92,Math.max(7,y+dy*100/bounds.height));
        mark.style.left=point.x+'%';
        mark.style.top=point.y+'%';
        for (const line of plot.querySelectorAll('line')) {
          const end=line.dataset.a===id?'1':line.dataset.b===id?'2':'';
          if (!end) continue;
          line.setAttribute('x'+end,mark.style.left);
          line.setAttribute('y'+end,mark.style.top);
        }
        state.positions.set(state.item.name+'/'+id,{x:point.x,y:point.y});
        placeLabel(mark,point.x);
      };
      mark.onlostpointercapture = ()=>{
        mark.onpointermove=null;
        if (moved) {
          mark.onclick = e=>e.stopPropagation();
          setTimeout(()=>{ mark.onclick=null; },0);
        }
        focus();
      };
    };
    function placeLabel(el,x) {
      el.classList.toggle('leftward', x<50 || (x>70 && plot.clientWidth-el.offsetLeft<115));
    }
    placeLabel(mark,parseFloat(mark.style.left));
  }
}

export function mountDesktop({spaceMark,showSource,openSearch,passed,onUpdate}) {
  const get=id=>document.getElementById(id);
  const root=document.querySelector('.workspace');
  const tile=item=>spaceMark(item).outerHTML;
  let s=initial(passed), graph;
  function sidebar() {
    const spaces=projects.map(item=>button('space:'+item.name,
      `${tile(item)}<span>${item.name}</span>${stats}<code>${icon('git')}${item.branch}</code>`,s.filter===item)).join('');
    const rows=sessionRows(s.filter,s.passed);
    const groups=['Needs you','Working','Done'].map(status=>{
      const group=rows.filter(row=>row.status===status);
      if (!group.length) return '';
      return `<div class="group">${status}<small>${group.length}</small></div>`+group.map(({item})=>button('session:'+item.name,
        `${logo(reviewerFor(item))}<span>${item.review} <small>· ${item.name}</small></span><code>${s.passed.has(item)?'now':item.age}</code>
        <i class="dot ${status.toLowerCase()}"></i>`,!s.page && item===s.item && s.pane==='review')).join('');
    }).join('');
    const idle=(s.filter?[s.filter]:projects).map(item=>
      button('author:'+item.name,logo('claude')+'<span>'+item.title+'</span><code>1d</code>',
        !s.page && s.item===item && s.pane==='decision')).join('');
    return `<aside class="desk-rail">
      <div class="line chrome">${button('detach',icon('dismiss'),undefined,'Close preview window')}
        ${wing}Raphael ${tool('search','v2-search','Search memory ⌘ K')}${tool('collapse','v2-sidebar-icon','Collapse sidebar')}</div>
      <div class="rail-scroll">
        <div class="line">Spaces ${tool('spaces','v2-plus','Open sample space')}</div>
        <div class="desk-spaces">${spaces}</div>
        <div class="line">Agents ${s.filter?button('clear',s.filter.name+icon('dismiss')):''}${tool('history','v2-history','Session history')}</div>
        <div class="desk-sessions">${groups}<div class="group">Idle <small>${s.filter?1:projects.length}</small></div>${idle}</div>
      </div>
      <div class="rail-bottom">
        ${button('settings',icon('v2-gear')+'Settings <kbd>⌘,</kbd>')}
        ${button('memory',wing+'<span>Memory · Search replay</span>',!!s.page,'Toggle Memory ⌘ I')}
      </div>
    </aside>`;
  }

  function header() {
    return `<div class="line desk-bar">
      ${tool('expand','v2-sidebar-icon','Show sidebar')}
      <b>Memory</b>${button('projects',tile(s.item)+s.item.name+' ▾',undefined,'Choose project')}
      ${choices('page',['Overview','Notes','Index'],s.page)}
      ${button('back','<kbd>esc</kbd> back to agents',undefined,'Back to agents')}
      ${button('memory','<kbd>⌘I</kbd> toggle',undefined,'Toggle Memory')}
    </div>`;
  }

  function reference(n) {
    return button('node:'+n.id, (n.kind==='agent'?logo(n.id):`<i class="shape ${n.kind}"></i>`)+`${n.label}${icon('next')}`);
  }
  function inspector() {
    const node=graph.nodes.find(n=>n.id===s.selected);
    const {id,kind,label,days}=node;
    const links=related(graph.all,id).filter(n=>graph.within.includes(n));
    const received=graph.all.edges.filter(e=>e.type==='given' && e.to===id).map(e=>e.from);
    const agent=kind==='session' && links.find(n=>n.kind==='agent');
    const details=Object.entries({...layers,project:'Project'}).map(([type,name])=>{
      const matches=links.filter(n=>n.kind===type && !received.includes(n.id));
      if (!matches.length) return '';
      const heading=kind==='session' && type==='note'?'Recorded':name;
      return `<div class="relations"><small>${heading} · ${matches.length}</small>${matches.map(reference).join('')}</div>`;
    }).join('');
    let action='';
    if (kind==='session') action=button('transcript:'+id,(id==='s0'||id==='s1'?'Open session ':'Transcript ')+icon('open'));
    if (kind==='doc' || kind==='note') action=button('note:'+id,'Edit '+icon('open'));
    if (kind==='file') action=button('file:'+id,'View file '+icon('open'));
    if (['decision','s0','s1'].includes(id)) action+=button('source',logo('claude')+'Original message '+icon('open'));
    return `<div class="node-info">
      <div class="line">${kind} ${agent?' · '+agent.label:''}${tool('close','dismiss','Close inspector')}</div>
      <strong>${label}</strong><small>${id==='global'?'Global':s.item.name} · ${age(days)}</small>
      <p class="node-copy"></p>
      ${received.length?`<div class="relations"><small>Given from memory</small>${links.filter(n=>received.includes(n.id)).map(reference).join('')}</div>`:''}
      <div class="actions">${action}</div>${details}
    </div>`;
  }

  function overview() {
    return `<div class="overview ${s.selected?'inspecting':''} ${s.savings?'metrics':''}">
      ${s.selected?'':estimates(s)}${graphView(s,graph,tile)}${s.selected?inspector():''}
      <div class="compact-switch">${button('metrics',s.savings?'Memory graph':short(replay.budgets[s.budget].reply)+' replay tokens '+icon('next'))}
        ${button('back','Back to agents '+icon('next'))}</div>
    </div>`;
  }
  function notes() {
    const entries=graph.all.nodes.filter(n=>['doc','note'].includes(n.kind));
    const entry=entries.find(n=>n.id===s.note);
    const key=fileKey(s.item,s.note);
    return `<div class="desk-notes">
      <div><input type="search" aria-label="Filter notes" placeholder="Filter notes">
        ${entries.map(n=>button('note:'+n.id,`<i class="shape ${n.kind}"></i>${n.label}`,n===entry)).join('')}
        <small hidden>Nothing here matches</small>
      </div>
      <div class="editor">
        <div class="line"><b>${entry.label}</b>${entry.id==='decision'?button('source','Original message '+icon('open')):''}</div>
        <small>${entry.id==='global'?'Global':s.item.name} · ${entry.kind==='doc'?'Project document':'Memory note'}</small>
        <textarea spellcheck="false" aria-label="Sample note"></textarea>
        <div class="actions">${button('save','Save')}${button('discard','Revert')}<small role="status">${s.drafts.has(key)?'Unsaved':s.saved.has(key)?'Saved in preview':''}</small></div>
        <small>Edits stay in this preview until you reload the page.</small>
      </div></div>`;
  }

  function index() {
    return `<div class="desk-index">
      <small>${s.scanned?'Scan complete':'Before you start'}</small><strong>Index this computer</strong>
      <p>Find Git repositories and read project documents so your agents can use them in a new session.</p>
      <div class="line">${icon('v2-folder')} ~/GitHub · 3 sample projects</div>
      <small>Simulation only. This page can’t read your Mac.</small>
      <div class="actions">${button('scan',s.scanned?'Turn off updates':'Start scan')}
        ${s.scanned?'3 projects · keeping index up to date':''}</div>
      <strong>Projects Raphael knows</strong>
      ${projects.map(item=>button('index:'+item.name,tile(item)+item.name+'<code>~/GitHub/'+item.name.toLowerCase()+'</code>'+icon('next'))).join('')}
    </div>`;
  }

  function changes(item) {
    const rows=patchLines(item).map(({text,number,sign})=>
      `<div data-sign="${sign}"><span>${number} ${sign}</span>${text}</div>`).join('');
    return `<div class="desk-changes">
      <div class="line">Changes ${stats}${tool('changes','dismiss','Close changes')}</div>
      ${button('fold',icon('next')+item.file+stats,!s.folded)}
      <div class="desk-patch" ${s.folded?'hidden':''}>${rows}</div>
      <small>${s.passed.has(item)?'1 test passed':'Ready to test'}</small>
    </div>`;
  }

  function terminal() {
    const item=s.item;
    const review=s.pane==='review';
    const reviewer=reviewerFor(item);
    const agent=review?reviewer:'claude';
    const done=s.passed.has(item);
    const recall=`<div class="exec">${wing} raphael.recall("${item.query}")</div>
        ${button('source',logo('claude')+item.title+' · Claude Code '+icon('open'))}`;
    return `<div class="line desk-bar tabs">
      ${tool('expand','v2-sidebar-icon','Show sidebar')}
      ${button('pane:review',logo(reviewer)+item.review,review)}
      ${button('pane:decision',logo('claude')+item.title,!review)}
      ${tool('history','v2-plus','Open another session')}
      <code>${icon('git')}${item.branch}</code>
      ${button('changes',icon('diff')+'Changes <kbd>⌘D</kbd>',s.diff)}
    </div>
    <div class="desk-task ${s.diff?'reviewing':''}">
      <div class="desk-console">
        <div class="line">${logo(agent)}<b>${agents[agent].name}</b><code>~/GitHub/${item.name.toLowerCase()}</code></div>
        <div class="ask">❯ ${review?item.question:item.rule}</div>
        ${review?recall:`<div class="exec">● Update(${item.file})</div>`}
        <p>${review?item.answer:item.reply}</p>
        ${done?`<div class="exec">❯ ${item.testCommand}</div><p role="status">✓ PASS · ${item.test}</p>`:''}
        <div class="actions">${button('run',icon('play')+(done?'Run again':'Run tests'))}
          ${button('changes',stats+' '+item.file, s.diff)}</div>
      </div>${s.diff?changes(item):''}
    </div>
    <div class="line desk-foot">${button('memory','◆ 3 from memory')}<code>${icon('git')}${item.branch}</code>${button('changes','Changes '+stats)}</div>`;
  }

  function overlay() {
    const titles={settings:'Settings',spaces:'Open sample space',projects:'Choose project',history:'Session history',
      transcript:'Session',file:'Project file'};
    let content;
    if (s.overlay==='settings') {
      content=`<small>Appearance</small>${choices('theme',['Graphite','Moss'],s.moss?'Moss':'Graphite')}
        <small>Keyboard shortcuts</small><p>⌘ K　Search memory<br>⌘ I　Toggle Memory<br>⌘ D　Changes<br>Esc　Back</p>`;
    } else if (s.overlay==='transcript' || s.overlay==='file') {
      const node=graph.all.nodes.find(n=>n.id===s.reading);
      const isSession=node.kind==='session';
      const links=related(graph.all,node.id);
      const by=links.find(n=>n.kind==='agent');
      content=`<b>${node.label}</b>
        <small>${by?logo(by.id)+' '+by.label+' · ':''}${s.item.name} · ${age(node.days)}</small>
        ${node.id==='f0'?`<pre>${patchLines(s.item).filter(l=>l.sign!=='−').map(l=>l.text).join('\n')}</pre>`:
          `<p>${node.body}</p>`}
        ${isSession?`<p>${links.filter(n=>n.kind==='file').map(n=>n.body).join(' ')}</p>`:''}`;
    } else if (s.overlay==='history') {
      content=projects.map(item=>button('session:'+item.name,logo(reviewerFor(item))+item.review+' · '+item.name)+
        button('author:'+item.name,logo('claude')+item.title+' · '+item.name)).join('');
    } else {
      content=projects.map(item=>button((s.overlay==='spaces'?'session:':'project:')+item.name,
        tile(item)+item.name+'<code>'+item.branch+'</code>',s.item===item)).join('');
    }
    return `<div class="shade"><div role="dialog" aria-label="${titles[s.overlay]}" class="popover">
      <div class="line">${titles[s.overlay]} ${tool('dismiss','dismiss','Close panel')}</div>${content}</div></div>`;
  }

  function render(target) {
    const all=memoryGraph(s.item);
    for (const n of all.nodes) Object.assign(n,s.positions.get(s.item.name+'/'+n.id));
    graph={all,...visibleGraph(all,parseInt(s.days)||Infinity,s.hidden)};
    if (!graph.nodes.some(n=>n.id===s.selected)) s.selected='';
    root.classList.toggle('moss',s.moss);
    const drawer=narrow() && s.drawer;
    root.classList.toggle('drawer',drawer);
    root.classList.toggle('compact',narrow() || s.collapsed);
    const content=s.page==='Notes'?notes():s.page==='Index'?index():s.page?overview():terminal();
    // Only static fixture strings enter the template. Edited notes use textContent or value below.
    root.innerHTML=sidebar()+`<div class="desk-main">${s.page?header():''}${content}</div>`+(s.overlay?overlay():'');
    root.querySelector('.desk-main').inert=Boolean(s.overlay || drawer);
    root.querySelector('aside').inert=Boolean(s.overlay);
    const plot=root.querySelector('.plot');
    if (plot) wirePlot(plot,s,graph);
    const text=id=>s.saved.get(fileKey(s.item,id)) ?? graph.all.nodes.find(n=>n.id===id).body;
    const copy=root.querySelector('.node-copy');
    if (copy) copy.textContent=text(s.selected);
    const editor=root.querySelector('textarea');
    if (editor) {
      const key=fileKey(s.item,s.note);
      editor.value=s.drafts.get(key) ?? text(s.note);
      editor.oninput=()=>{
        s.drafts.set(key,editor.value);
        root.querySelector('[role=status]').textContent='Unsaved';
      };
      const filter=root.querySelector('input');
      filter.oninput=()=>{
        const buttons=root.querySelectorAll('.desk-notes [data-do^="note:"]');
        for (const b of buttons) b.hidden=!b.textContent.toLowerCase().includes(filter.value.toLowerCase());
        filter.parentNode.querySelector('small').hidden=[...buttons].some(b=>!b.hidden);
      };
    }
    onUpdate(s.item,s.budget);
    if (target) {
      const el=root.querySelector(`[data-do="${CSS.escape(target)}"]`);
      (el?.offsetWidth && !el.closest('[inert]')?el:root).focus({preventScroll:true});
    }
  }

  function project(item) {
    s.item=item;
    s.note='decision';
    s.selected='';
    s.savings=false;
  }
  function session(item,pane='review') {
    s.pane=pane;
    s.page='';
    s.diff=s.folded=false;
    if (s.filter && item!==s.filter) s.filter=null;
    project(item);
  }
  function detach(closed) {
    s.drawer=false;
    s.overlay='';
    root.hidden=closed;
    get('background').hidden=!closed;
    if (closed) {
      get('running').textContent='Running '+s.item.name+' tests in the background…';
      get('restore').focus({preventScroll:true});
    } else {
      s.passed.add(s.item);
      render('run');
    }
  }
  function act(action) {
    const [key,value]=action.split(':');
    const item=projects.find(p=>p.name===value);
    let focus=action;
    s.drawer=false;
    s.overlay='';
    switch (key) {
      case 'expand': s.collapsed=false;s.drawer=narrow();focus='collapse';break;
      case 'collapse': s.collapsed=true;focus='expand';break;
      case 'spaces': case 'settings': case 'projects': case 'history':
        s.overlay=key;focus='dismiss';break;
      case 'theme': s.moss=value==='Moss';s.overlay='settings';break;
      case 'dismiss': break;
      case 'search': render('search');openSearch();return;
      case 'detach': detach(true);return;
      case 'source': showSource(s.item);return;
      case 'space':
        s.filter=s.filter===item?null:item;
        if (s.page) project(item);else session(item);
        break;
      case 'clear': s.filter=null;break;
      case 'session': case 'author': session(item,key==='author'?'decision':'review');break;
      case 'index': case 'project':
        project(item);s.filter=null;
        if (key==='index') s.page='Overview';
        focus='projects';break;
      case 'memory': case 'back':
        if (s.page) {s.page='';s.filter=null;focus='pane:'+s.pane;}
        else {s.page='Overview';project(s.item);focus='page:Overview';}
        break;
      case 'page': s.page=value;s.savings=false;s.selected='';break;
      case 'days': s.days=value;break;
      case 'budget': s.budget=value;break;
      case 'metrics': s.savings=!s.savings;s.selected='';break;
      case 'layer': if (s.hidden.has(value)) s.hidden.delete(value);else s.hidden.add(value);break;
      case 'tidy':
        for (const n of graph.all.nodes) s.positions.delete(s.item.name+'/'+n.id);
        s.selected='';break;
      case 'node': {
        const target=graph.all.nodes.find(n=>n.id===value);
        s.hidden.delete(target.kind);
        if (!graph.within.includes(target)) s.days='All';
        s.selected=s.selected===value?'':value;
        focus=s.selected?'close':action;
        break;
      }
      case 'close': focus='node:'+s.selected;s.selected='';break;
      case 'transcript': case 'file':
        if (value==='s0') session(s.item,'decision');
        else if (value==='s1') session(s.item);
        else {s.overlay=key;s.reading=value;focus='dismiss';}
        break;
      case 'note': s.note=value;s.page='Notes';break;
      case 'save': case 'discard': {
        const id=fileKey(s.item,s.note);
        if (key==='save') s.saved.set(id,root.querySelector('textarea').value);
        s.drafts.delete(id);break;
      }
      case 'scan': s.scanned=!s.scanned;break;
      case 'pane': s.pane=value;break;
      case 'changes': s.diff=!s.diff; s.folded=false;break;
      case 'fold': s.folded=!s.folded;break;
      case 'run': s.passed.add(s.item);break;
      default: return;
    }
    render(focus);
  }
  root.onclick=event=>{
    const trigger=event.target.closest('[data-do]');
    if (trigger) act(trigger.dataset.do);
    else if (event.target.matches('.shade')) act('dismiss');
    else if (s.drawer && narrow() && !event.target.closest('aside')) act('collapse');
    else if (event.target.closest('.plot') && s.selected) act('close');
  };
  root.onkeydown=event=>{
    const cmd=event.ctrlKey || event.metaKey;
    const key=event.key.toLowerCase();
    let action;
    if (key==='escape') {
      if (s.overlay) action='dismiss';
      else if (s.drawer && narrow()) action='collapse';
      else if (s.page==='Overview' && s.selected) action='close';
      else if (s.page) action='back';
      else if (s.diff) action='changes';
    } else if (cmd && !s.overlay) {
      if (key==='i') action='memory';
      if (key===',') action='settings';
      if (key==='d' && !s.page) action='changes';
      if (key==='s' && s.page==='Notes') action='save';
    }
    if (action) {event.preventDefault();act(action);}
  };
  get('restore').onclick=()=>{
    if (narrow()) s.diff=false;
    if (s.page) {s.page='';s.filter=null;s.selected='';s.diff=false;}
    detach(false);
  };
  for (const id of ['away','reveal']) get(id).onclick=()=>{
    if (id==='away') detach(true);
    else {
      if (root.hidden) detach(false);
      s.hidden.clear();s.days='30 days';s.page='Overview';s.overlay='';s.drawer=s.savings=false;
      s.selected='decision';
      render('close');
    }
    get('preview').scrollIntoView({block:'center'});
  };
  matchMedia('(max-width: 960px)').addEventListener('change',()=>{s.drawer=false;render();});
  render();
  return {
    setBudget(budget) {
      s.budget=budget;
      render();
    },
    select(item) {
      if (root.hidden) {
        root.hidden=false;
        get('background').hidden=true;
      }
      if (s.item!==item) {
        project(item);
        s.pane='review';
        s.filter=null;
        s.overlay='';
      }
      render();
    },
    reviewChange() {
      session(s.item);
      s.diff=true;
      s.overlay='';
      s.drawer=false;
      root.hidden=false;
      get('background').hidden=true;
      render('changes');
      get('preview').scrollIntoView({block:'center'});
    }
  };
}
