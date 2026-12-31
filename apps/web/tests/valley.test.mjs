import test from 'node:test';
import assert from 'node:assert/strict';
import { projects, commandSteps, editFor, findMatches, citation, globalNote, memoryFor, patchLines } from '../projects.mjs';

test('workspace queries resolve to the same cited decision in the palette', () => {
  for (const item of projects) {
    assert.deepEqual(findMatches(item.query.split(' ')[0]), [item]);
    assert.match(citation(item), new RegExp(item.name.toLowerCase() + '/claude.jsonl:' + item.line + '$'));
  }
});

test('the user can search across projects and clear a failed query', () => {
  assert.equal(findMatches('   ').length, 3);
  assert.deepEqual(findMatches('RELAY    retry'), [projects[1]]);
  assert.deepEqual(findMatches('backup orbit'), []);
  assert.deepEqual(findMatches('<script>'), []);
  assert.deepEqual(findMatches(''), projects);
});

test('switching spaces changes both project fields but retains the global preference', () => {
  for (const item of projects) {
    assert.deepEqual(memoryFor(item), {
      decision: item.rule, file: item.file, preference: globalNote.title
    });
  }
});

test('desktop and tablet patches share a single replacement and preserve line numbers', () => {
  for (const project of projects) {
    const lines = patchLines(project);
    const edits = lines.filter(l => l.sign !== ' ');
    assert.deepEqual(edits.map(l => l.sign), ['−', '+']);
    assert.equal(edits[0].number, edits[1].number);
    assert.notEqual(edits[0].text, edits[1].text);
    assert.deepEqual(lines.filter(l => l.sign !== '−').map(l => l.number), [1,2,3,4,5,6]);
  }
});

test('every handoff shows the Codex review of the cited Claude turn and the actual edit', () => {
  for (const item of projects) {
    assert.equal(item.mobileAgent, 'codex');
    assert.match(citation(item), /claude\.jsonl:/);
    assert.deepEqual(editFor(item), {
      before: '− ' + item.context[2].trim(),
      after: '+ ' + item.context[3].trim()
    });
  }
});

test('each terminal example follows the active project through its cited source', () => {
  for (const item of projects) {
    const steps = commandSteps(item);
    assert.deepEqual(steps.map(step => step.tool), ['locate','brief','recall','open']);
    const [locate, brief, recall, open] = steps;
    assert.equal(locate.args, item.name);
    assert.equal(brief.args, item.name);
    assert.equal(brief.lines[1][1], item.file);
    assert.equal(recall.args, JSON.stringify(item.query));
    assert.equal(recall.lines[1][1], citation(item));
    assert.equal(open.args, citation(item));
    assert.equal(open.lines[1][1], item.rule);
  }
});
