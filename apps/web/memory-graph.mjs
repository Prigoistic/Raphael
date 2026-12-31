import { agents, globalNote } from './projects.mjs';

// Terminal recognition (including Antigravity) is separate from indexed history.
export const reviewerFor = item => item.mobileAgent;

export const layers = {session:'Sessions', agent:'Agents', file:'Files', doc:'Docs', note:'Notes'};
const fixtures = {
  Atlas: ['restore.ts','store.ts','backup.test.ts','prune.ts','archive.ts','Write atomically','Verify restores'],
  Relay: ['client.rs','queue.rs','retry.rs','server.rs','limits.rs','Cap retries','Respect timeouts'],
  Orbit: ['lexer.py','tokens.py','test_parser.py','syntax.py','ast.py','Cover empty input','Keep tests local']
};

// Stable locations let visitors trace a path as they hide layers or change the time window.
export function memoryGraph(project) {
  const [a,b,c,d,e,policy,check] = fixtures[project.name];
  const nodes = [], edges = [];
  function add(id, kind, label, x, y, body = '', days = 0) {
    nodes.push({id, kind, label, x, y, body, days});
  }
  const connect = (from,to,type='touched') => edges.push({from,to,type});
  add('project','project',project.name,50,48);
  add('claude','agent',agents.claude.name,40,45);
  add('codex','agent',agents.codex.name,60,49);
  connect('project','claude');
  connect('project','codex');
  const files = [project.file,a,b,c,d,e,'README.md','AGENTS.md','CLAUDE.md'];
  const positions = [[23,32],[44,11],[68,17],[78,37],[81,60],[64,84],[40,88],[22,71],[32,20]];
  files.forEach((label,i) => add('f'+i,i<6?'file':'doc',label,...positions[i],[
    project.reply, 'Check the input before starting work.', 'Report errors to the caller.',
    project.test, 'Use the project defaults.', 'Return early on failure.',
    project.name+' development guide. Run '+project.testCommand+' before merging.',
    'Keep each patch focused. Include a test for the changed behavior.',
    'Check the project notes before editing '+project.file+'.'
  ][i], [0,4,2,0,10,32,1,0,1][i]));
  add('decision','note',project.title,18,51,project.rule,1);
  add('policy','note',policy,60,26,policy+'. Check '+a+' for the current implementation.',4);
  add('check','note',check,50,76,check+' with '+project.testCommand+'.',2);
  add('global','note',globalNote.title,72,70,'Keep explanations short and include test results.');
  const sessions = [
    [project.title,'claude',1,[0,8],'decision'],
    [project.review,reviewerFor(project),0,[0,3,7],'global'],
    ['Inspect '+a,'claude',4,[1,7],'policy'],
    ['Check '+b,'codex',2,[2,6],'check'],
    ['Update '+c,'claude',5,[3,7]],
    ['Run tests','codex',0,[3,6]],
    ['Update docs','claude',1,[6,8]],
    ['Inspect '+d,'codex',10,[4,7]],
    ['Review '+e,'codex',32,[5,7]],
    ['Check defaults','claude',14,[4,8]],
    ['Verify '+a,'codex',6,[1,2]],
    ['Check '+project.file,'claude',12,[0,7]]
  ];
  sessions.forEach(([label,agent,days,refs,note],i) => {
    const id = 's'+i;
    const angle = Math.PI * (1.15 + [0,5,1,3,4,6,10,7,8,9,2,11][i]/6);
    add(id,'session',label,50+21*Math.cos(angle),49+20*Math.sin(angle),
      i===0 ? project.rule : i===1 ? project.answer : refs.map(r=>files[r]).join(' · '), days);
    connect(agent,id);
    refs.forEach(r=>connect(id,'f'+r));
    if (note) connect(id,note,'recorded');
  });
  for (const [from,to] of [['decision','s1'],['check','s5'],['policy','s3'],['f7','s5'],['f8','s1']]) connect(from,to,'given');
  return { nodes, edges };
}

export function visibleGraph(graph, days, hidden) {
  const within = graph.nodes.filter(n=>n.days < days);
  const nodes = within.filter(n=>!hidden.has(n.kind));
  const ids = new Set(nodes.map(n=>n.id));
  const edges = graph.edges.filter(e=>ids.has(e.from) && ids.has(e.to));
  return { within, nodes, edges };
}

export function related({nodes,edges}, id) {
  const ids = new Set(edges.filter(e=>e.from===id || e.to===id).flatMap(e=>[e.from,e.to]));
  return nodes.filter(n=>n.id!==id && ids.has(n.id));
}

// Frozen local recall replay, 2026-12-23. Aggregates only. See docs/website.md.
// Budget is Raphael's approximate target. All response and source counts use o200k_base.
export const replay = {
  searches:16, sessions:7, matched:15,
  budgets:{
    '500': {full:14347, once:9551, reply:8387, shorter:9, citations:54},
    '1k':  {full:27616, once:15991, reply:17343, shorter:11, citations:109},
    '2k':  {full:31568, once:18320, reply:19207, shorter:11, citations:120}
  }
};

export function tokenBreakdown(budget) {
  const data = replay.budgets[budget];
  const compare = baseline => {
    const difference = baseline - data.reply;
    const percent = (100 * Math.abs(difference) / baseline).toFixed(1);
    return {difference, percent, direction:difference < 0 ? 'more' : 'fewer'};
  };
  return {...data, perSearch:compare(data.full), perSession:compare(data.once)};
}
