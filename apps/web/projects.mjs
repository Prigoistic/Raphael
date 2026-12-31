// Process names mirror the v2 terminal detector. Only two have transcript readers.
export const agents = {
  claude: { name: 'Claude Code', process: 'claude', indexed: true },
  codex: { name: 'Codex', process: 'codex', indexed: true },
  antigravity: { name: 'Antigravity', process: 'antigravity' },
  cursor: { name: 'Cursor', process: 'cursor-agent' },
  gemini: { name: 'Gemini CLI', process: 'gemini' },
  grok: { name: 'Grok Build', process: 'grok' },
  opencode: { name: 'OpenCode', process: 'opencode' },
};

// Fictional examples shared by the workspace, search palette and memory panel.
export const projects = [
  {
    summary: 'Keep it. A crash can corrupt the newest backup.', age: '2m', testCommand: 'npm test backup',
    name: 'Atlas', mobileAgent: 'codex', status: 'Needs you', title: 'Backup retention', review: 'Review cleanup',
    branch: 'fix/retention', file: 'backup.ts', line: 42, query: 'backup policy',
    rule: 'Keep the last two backups. A crash can leave the newest file half written.',
    context: [
      'function prune(files) {',
      '  const recent = sort(files)',
      '  const keep = 1',
      '  const keep = 2',
      '',
      '  return recent.slice(keep)',
      '}'
    ],
    reply: 'Updated the cleanup job. It now keeps two copies.',
    question: 'Can I delete the previous backup?',
    answer: 'Keep it. If the latest write failed, the previous backup is our recovery copy.',
    test: 'retains two backups'
  },
  {
    summary: 'Stagger retries so clients reconnect at different times.', age: 'now', testCommand: 'cargo test retry',
    name: 'Relay', mobileAgent: 'codex', status: 'Working', title: 'Retry timing', review: 'Review uploads',
    branch: 'fix/retry', file: 'upload.rs', line: 18, query: 'retry delay',
    rule: 'Add a random delay before each retry. All our clients reconnect at once.',
    context: [
      'async fn retry() {',
      '  log("retrying");',
      '  sleep(2000);',
      '  sleep(1000 + jitter());',
      '',
      '  upload().await;',
      '}'
    ],
    reply: 'Upload retries now start at different times.',
    question: 'Why do retry times vary?',
    answer: 'We stagger retries so the clients don’t all hit the server at once.',
    test: 'spreads out retries'
  },
  {
    summary: 'Keep the test beside the parser.', age: '3h', testCommand: 'pytest src',
    name: 'Orbit', mobileAgent: 'codex', status: 'Done', title: 'Test layout', review: 'Review parser',
    branch: 'refactor/tests', file: 'parser.py', line: 71, query: 'test files',
    rule: 'Put each test next to its module so we can move them together.',
    context: [
      'project/',
      '  src/parser.py',
      '  tests/test_parser.py',
      '  src/test_parser.py',
      '',
      '  src/lexer.py',
      '  src/test_lexer.py'
    ],
    reply: 'Moved the test next to parser.py.',
    question: 'Where should I add the new parser test?',
    answer: 'In src/test_parser.py, beside parser.py. That keeps the two files together when we move the module.',
    test: 'parses an empty file'
  }
];
export function patchLines(project) {
  return project.context.map((text, index) => ({
    text, number: index < 3 ? index + 1 : index,
    sign: index === 2 ? '−' : index === 3 ? '+' : ' '
  }));
}

export function editFor(item) {
  const [before, after] = patchLines(item).filter(line => line.sign !== ' ');
  return {before:before.sign + ' ' + before.text.trim(), after:after.sign + ' ' + after.text.trim()};
}

export const globalNote = {name: 'Global', title: 'Use concise replies'};

export function findMatches(query) {
  const words = query.trim().toLowerCase().split(/\s+/);
  return projects.filter(({name,title,file,rule}) => {
    const text = [name,title,file,rule].join(' ').toLowerCase();
    return words.every(word => text.includes(word));
  });
}

export function memoryFor(project) {
  return { decision: project.rule, file: project.file, preference: globalNote.title };
}

export function citation(project) {
  return project.name.toLowerCase() + '/claude.jsonl:' + project.line;
}

// Condensed examples of v2's CLI and read-only MCP tools. No shell is invoked.
export function commandSteps(item) {
  const ref = citation(item);
  return [
    {
      tool:'locate', label:'Find the project', args:item.name,
      lines:[['Project', '~/GitHub/' + item.name.toLowerCase()], ['Branch', item.branch], ['File', item.file]]
    },
    {
      tool:'brief', label:'Catch up on recent work', args:item.name,
      lines:[['Recent work', item.reply], ['Files changed', item.file], ['Conventions', 'Run ' + item.testCommand + ' before merging.']]
    },
    {
      tool:'recall', label:'Find a past decision', args:'"' + item.query + '"',
      lines:[['Claude Code · ' + item.title, item.rule.split('. ')[0] + '.'], ['Source', ref]]
    },
    {
      tool:'open', label:'Read the original message', args:ref,
      lines:[['Source', ref], ['You to Claude Code · Yesterday', item.rule]]
    }
  ];
}

// Same FNV-1a path seed and mirrored tile as v2 theme.rs and marks.rs.
export function projectTile(project) {
  const tiles = ['#d0784c','#3c9c97','#5a86c8','#9a9a55','#b0705a','#6f8f6a'];
  const path = '/Users/demo/GitHub/' + project.name.toLowerCase();
  let seed = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(path)) seed = Math.imul(seed ^ byte, 0x01000193) >>> 0;
  const color = tiles[seed % tiles.length];
  const rows = Array.from({length: 5}, () => {
    const [a,b,c] = Array.from({length: 3}, () => {
      seed = Math.imul(seed ^ (seed >>> 15), 2246822519) >>> 0;
      return seed % 10 < 5;
    });
    return [a,b,c,b,a];
  });
  return { color, rows };
}

export function sessionRows(space, passed) {
  const groups = ['Needs you','Working','Done'];
  return projects.filter(item => !space || item === space)
    .map(item => ({ item, status: passed.has(item) ? 'Done' : item.status }))
    .sort((a,b) => groups.indexOf(a.status) - groups.indexOf(b.status));
}
