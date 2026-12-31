import test from 'node:test';
import assert from 'node:assert/strict';
import { projects } from '../projects.mjs';
import { reviewerFor, memoryGraph, related, visibleGraph, replay, tokenBreakdown, layers } from '../memory-graph.mjs';

test('each project connects the original decision to its reviewer and changed file', () => {
  for (const item of projects) {
    const graph = memoryGraph(item);
    assert.equal(new Set(graph.nodes.map(n=>n.id)).size,graph.nodes.length);
    const decision = graph.nodes.find(n=>n.id==='decision');
    assert.equal(decision.body,item.rule);
    assert.deepEqual(related(graph,decision.id).map(n=>n.label),[item.title,item.review]);
    assert.ok(related(graph,'s1').some(n=>n.label===item.file));
    assert.ok(related(graph,'s1').some(n=>n.id===reviewerFor(item)));
    assert.ok(related(graph,'s0').some(n=>n.id==='claude'));
    assert.ok(graph.edges.some(e=>e.from==='decision' && e.to==='s1' && e.type==='given'));
    assert.ok(graph.edges.some(e=>e.from==='s0' && e.to==='decision' && e.type==='recorded'));
  }
});

test('time windows and hidden layers remove incident edges without mutating the full graph', () => {
  const graph = memoryGraph(projects[0]);
  const sizes = [7,30,Infinity].map(days=>visibleGraph(graph,days,new Set()).nodes.length);
  assert.ok(sizes[0]<sizes[1] && sizes[1]<sizes[2]);
  for (const kind of Object.keys(layers)) {
    const view = visibleGraph(graph,7,new Set([kind]));
    assert.ok(view.nodes.every(n=>n.kind!==kind && n.days<7));
    assert.ok(view.nodes.length<view.within.length);
    const ids = new Set(view.nodes.map(n=>n.id));
    assert.ok(view.edges.every(edge=>ids.has(edge.from) && ids.has(edge.to)));
  }
  const empty=visibleGraph(graph,Infinity,new Set(Object.keys(layers)));
  assert.deepEqual(empty.nodes.map(n=>n.id),['project']);
  assert.equal(empty.edges.length,0);
  assert.deepEqual(graph,memoryGraph(projects[0]));
});

test('replay reports both comparisons, including the session-level increase', () => {
  const {perSearch,perSession} = tokenBreakdown('1k');
  assert.deepEqual(perSearch, {difference:10273, percent:'37.2', direction:'fewer'});
  assert.deepEqual(perSession, {difference:-1352, percent:'8.5', direction:'more'});
});

test('each budget compares the same reply with both full-record baselines', () => {
  for (const budget of Object.keys(replay.budgets)) {
    const row = tokenBreakdown(budget);
    assert.equal(row.reply + row.perSearch.difference, row.full);
    assert.equal(row.reply + row.perSession.difference, row.once);
    assert.ok(row.once <= row.full && row.shorter <= replay.matched);
  }
  assert.equal(tokenBreakdown('500').perSession.direction, 'fewer');
  assert.equal(tokenBreakdown('2k').perSession.direction, 'more');
});
