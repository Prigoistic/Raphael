import { records, searchArchive } from './archive.mjs';

// One query and one set of filters, matching the native workspace contract.
export class PreviewState {
  constructor(archive = records) {
    this.archive = archive;
    this.query = ''; this.kind = 'all'; this.source = 'All sources';
    this.view = 'results'; this.selected = null;
  }
  get results() { return searchArchive(this.query, this.kind, this.view, this.archive, this.source); }
  get selection() { return this.results.find(record => record.id === this.selected) || null; }
  update(patch) {
    for (const key of ['query', 'kind', 'source', 'view']) if (key in patch) this[key] = patch[key];
    if (!this.results.some(record => record.id === this.selected)) {
      this.selected = this.selected || this.query.trim() ? this.results[0]?.id || null : null;
    }
  }
  select(id) { if (this.results.some(record => record.id === id)) this.selected = id; }
  move(direction) {
    const items = this.results.slice(0, 8);
    if (!items.length) { this.selected = null; return; }
    const index = items.findIndex(record => record.id === this.selected);
    this.selected = items[Math.min(items.length - 1, Math.max(0, index + direction))].id;
  }
  reveal(record, query) {
    this.update({ query, kind: 'all', source: 'All sources', view: 'results' });
    this.select(record.id);
  }
}

export function conversationMessages(record) {
  if (record.kind !== 'conversation' || record.metadataOnly) return [];
  return [...record.text.matchAll(/\[(User|Assistant|Tool)\]\n([\s\S]*?)(?=\n\n\[(?:User|Assistant|Tool)\]\n|$)/g)]
    .map((match, index) => ({ id: `${record.id}:${index}`, role: match[1] === 'Assistant' ? 'Agent' : match[1] === 'User' ? 'You' : 'Tool', text: match[2] }));
}
