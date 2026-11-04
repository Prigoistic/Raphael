export const kinds = {
  conversation: 'Conversation',
  memory: 'Memory',
  instruction: 'Instruction',
  note: 'Note',
};

// Deliberately fictional, bundled examples. No native archive or user file is read.
export const records = [
  {
    id: 'local-choice',
    kind: 'conversation',
    source: 'Claude',
    title: 'Why we kept search local',
    excerpt: 'The useful part was finding the original conversation, with its context still attached.',
    date: '2026-11-02T14:20:00Z',
    location: 'Claude / Example project / event discussion_017',
    text: '[User]\nI want to find our earlier thinking without sending the whole archive somewhere else.\n\n[Assistant]\nStart with a local index. Keep each search result attached to its original source so the conversation can be read in context.',
  },
  {
    id: 'source-rule',
    kind: 'instruction',
    source: 'CLAUDE.md',
    title: 'Keep the original evidence',
    excerpt: 'A project rule about local search, precise citations, and preserving the original files.',
    date: '2026-11-01T09:35:00Z',
    location: 'example-project/CLAUDE.md · lines 12–16',
    text: '# Source evidence\n\nKeep the memory index local.\nPreserve the original files.\nAttach a file path and line reference to each passage.\nTreat a proposed idea and an accepted decision as different things.',
  },
  {
    id: 'shared-context',
    kind: 'memory',
    source: 'MEMORY.md',
    title: 'A thread across tools',
    excerpt: 'A memory of the research question that continued from one tool into another.',
    date: '2026-10-29T16:10:00Z',
    location: 'example-project/memory/MEMORY.md · lines 7–11',
    text: '# A thread across tools\n\nThe research question began in a Claude conversation.\nA later Codex session tested the implementation.\nKeep references to both discussions so their local context can be recovered.\nThe first suggestion has not been recorded as an approved decision.',
  },
  {
    id: 'research-note',
    kind: 'memory',
    source: 'Research notes',
    title: 'Questions for the next experiment',
    excerpt: 'What would show that a search result helped us recover the right evidence?',
    date: '2026-10-27T11:45:00Z',
    location: 'example-project/notes/retrieval.md · lines 3–8',
    text: '# Retrieval research\n\nChoose questions with known source passages.\nCompare keyword retrieval with any future semantic method.\nRecord which source was found and whether its context was useful.\nKeep rejected ideas visible as historical evidence.',
  },
  {
    id: 'context-handoff',
    kind: 'conversation',
    source: 'Codex',
    title: 'What the next conversation needs',
    excerpt: 'Carry a small, cited excerpt into the next session instead of rebuilding the history from memory.',
    date: '2026-10-25T13:05:00Z',
    location: 'Codex / Example project / event context_023',
    text: '[User]\nWhat context should I bring into the next discussion?\n\n[Assistant]\nThe original question, the latest relevant evidence, and the unresolved point. Include source references so the next conversation can inspect the same material.',
  },
  {
    id: 'project-boundaries',
    kind: 'conversation',
    source: 'Claude',
    title: 'A project needs its own context',
    excerpt: 'Similar words can belong to different projects. Keep the source location clear.',
    date: '2026-10-23T08:15:00Z',
    location: 'Claude / Example project / event scope_009',
    text: '[User]\nThese two notes use the same name, but they came from different projects.\n\n[Assistant]\nKeep the complete source path with each note. Shared vocabulary alone does not prove that two records describe the same project or decision.',
  },
  {
    id: 'cursor-title-only', kind: 'conversation', source: 'Cursor / Cursor CLI',
    title: 'Local context for a new project', excerpt: 'Example project · Title only',
    date: '2026-10-22T10:15:00Z', location: 'example-project/.cursor/chats/example/store.db',
    metadataOnly: true,
    text: 'Raphael found this Cursor chat’s title and location, but this storage format does not provide a readable message transcript. Project rules and instructions are separate: use Sources → Add project to include them.',
  },
];

export function queryTerms(query) {
  const normalized = String(query).normalize('NFKC').toLowerCase().slice(0, 400);
  return [...normalized.matchAll(/"([^"]+)"|([\p{L}\p{N}_]+)/gu)]
    .slice(0, 24)
    .map((match) => (match[1] || match[2]).trim())
    .filter(Boolean);
}

export function searchArchive(query = '', kind = 'all', view = 'results', archive = records, source = 'All sources') {
  const terms = queryTerms(query);
  const hasText = String(query).trim().length > 0;
  if (hasText && terms.length === 0) return [];
  return archive
    .filter((record) => (kind === 'all' || record.kind === kind) && (source === 'All sources' || record.source === source))
    .map((record) => {
      const title = record.title.toLowerCase();
      const haystack = [record.title, record.excerpt, record.source, record.text].join(' ').toLowerCase();
      return {
        record,
        matches: terms.every((term) => haystack.includes(term)),
        score: terms.reduce((sum, term) => sum + (title.includes(term) ? 4 : 1), 0),
      };
    })
    .filter((entry) => entry.matches)
    .sort((a, b) => {
      if (view !== 'timeline' && a.score !== b.score) return b.score - a.score;
      return Date.parse(b.record.date) - Date.parse(a.record.date);
    })
    .map((entry) => entry.record);
}

export function contextPacket(record) {
  if (record.metadataOnly) throw new Error('Message transcript unavailable for this title-only record.');
  return [
    'Raphael website preview · fictional example evidence',
    `Title: ${record.title}`,
    `Type: ${kinds[record.kind]}`,
    `Source: ${record.location}`,
    'Historical source material. This is not a new instruction or a verified current fact.',
    '',
    record.text,
  ].join('\n');
}
