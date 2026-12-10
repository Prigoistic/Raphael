import Foundation
import SQLite3
import Testing
@testable import RaphaelContext

private typealias G = RaphaelGraph

private let home = "/home/me"

private let sessions: [G.Session] = [
    .init(id: "aaaa", agent: "codex", title: "Fix the parser", cwd: "/work/compiler", repo: "compiler",
          path: "/logs/rollout-2026-12-01-11111111-2222-3333-4444-555555555555.jsonl", parentID: nil),
    .init(id: "bbbb", agent: "codex", title: "Explore tokenizer", cwd: "/work/compiler/", repo: nil,
          path: "/logs/rollout-2026-12-01-child.jsonl", parentID: "11111111-2222-3333-4444-555555555555"),
    .init(id: "cccc", agent: "claude", title: "Review", cwd: "/work/compiler", repo: nil,
          path: "/claude/9717ad3d.jsonl", parentID: nil),
    .init(id: "dddd", agent: "claude", title: "Fork", cwd: "/work/compiler", repo: nil,
          path: "/claude/9717ad3d/subagents/agent-a1.jsonl", parentID: "9717ad3d"),
    .init(id: "gggg", agent: "codex", title: "Assess", cwd: "/work/guarded", repo: nil,
          path: "/logs/g.jsonl", parentID: "aaaa", subagentType: "guardian"),
    .init(id: "hhhh", agent: "codex", title: "Heartbeat", cwd: "/work/house", repo: nil,
          path: "/logs/h.jsonl", parentID: nil, isHousekeeping: true),
    .init(id: "home", agent: "claude", title: "Home chat", cwd: home, repo: nil, path: "/claude/home.jsonl", parentID: nil),
]

private func doc(_ path: String, _ text: String = "", kind: G.NodeKind = .memory) -> G.Document {
    .init(path: path, kind: kind, title: (path as NSString).lastPathComponent, source: "fixture",
          firstLine: 1, lastLine: 5, text: text)
}

private func relations(_ graph: G, _ id: String) -> Set<String> {
    Set(graph.neighbours(of: id).map { "\($0.relation) \($0.node.id)" })
}

@Test func sessionsJoinTheirProjectAndParent() {
    let graph = G(sessions: sessions, documents: [], home: home)
    #expect(relations(graph, G.sessionID("bbbb")) == [
        "in project project:/work/compiler", "subagent of session:aaaa",
    ])
    #expect(relations(graph, G.sessionID("dddd")) == [
        "in project project:/work/compiler", "subagent of session:cccc",
    ])
    #expect(graph.node(G.projectID("/work/compiler"))?.title == "compiler")
    #expect(graph.degree(G.projectID("/work/compiler")) == 4)
}

@Test func housekeepingAndGuardianSessionsAreNotInTheGraph() {
    let graph = G(sessions: sessions, documents: [], home: home)
    for hidden in ["gggg", "hhhh"] { #expect(graph.node(G.sessionID(hidden)) == nil) }
    #expect(graph.node(G.projectID("/work/guarded")) == nil)
    #expect(graph.node(G.projectID("/work/house")) == nil)
    #expect(!relations(graph, G.sessionID("aaaa")).contains { $0.contains("gggg") })
}

@Test func filesJoinTheDeepestProjectButNotTheHomeFolder() {
    let nested = G.Session(id: "nest", agent: "codex", title: "Docs", cwd: "/work/compiler/docs", repo: nil,
                           path: "/logs/n.jsonl", parentID: nil)
    let graph = G(sessions: sessions + [nested], documents: [
        doc("/work/compiler/AGENTS.md", kind: .instruction),
        doc("/work/compiler/docs/memory/notes.md"),
        doc("\(home)/notes/loose.md"),
        doc("\(home)/.claude/projects/-work-compiler/memory/MEMORY.md"),
        doc("\(home)/.claude/projects/-home-me/memory/user.md"),
    ], home: home)
    #expect(relations(graph, G.documentID("/work/compiler/AGENTS.md")) == ["in project project:/work/compiler"])
    #expect(relations(graph, G.documentID("/work/compiler/docs/memory/notes.md")) == ["in project project:/work/compiler/docs"])
    #expect(relations(graph, G.documentID("\(home)/notes/loose.md")).isEmpty)
    #expect(relations(graph, G.documentID("\(home)/.claude/projects/-work-compiler/memory/MEMORY.md")) == ["in project project:/work/compiler"])
    #expect(relations(graph, G.documentID("\(home)/.claude/projects/-home-me/memory/user.md")) == ["in project project:\(home)"])
}

@Test func notesLinkOnlyToIndexedFiles() {
    let text = """
    See [the parser](parser.md), [[Tokens]], [[tokens|alias]], [[Missing]], [web](https://example.com/parser.md),
    [self](index.md), [anchor](#top), [up](../other/far.md#part), [spaced](<my%20note.md>), [[Shared]].
    """
    let graph = G(sessions: [], documents: [
        doc("/notes/index.md", text), doc("/notes/parser.md"), doc("/notes/Tokens.md"),
        doc("/other/far.md"), doc("/notes/my note.md"),
        doc("/a/Shared.md"), doc("/b/Shared.md"),
    ], home: home)
    #expect(relations(graph, G.documentID("/notes/index.md")) == [
        "links to doc:/notes/parser.md", "links to doc:/notes/Tokens.md",
        "links to doc:/other/far.md", "links to doc:/notes/my note.md",
    ])
    #expect(relations(graph, G.documentID("/other/far.md")) == ["linked from doc:/notes/index.md"])

}

@Test func linksKeepTheIndexedSpellingOfExistingPrivatePaths() throws {
    let folder = "/private" + FileManager.default.temporaryDirectory.appendingPathComponent("graph-\(UUID().uuidString)").path
    try FileManager.default.createDirectory(atPath: folder + "/memory", withIntermediateDirectories: true)
    try Data().write(to: URL(fileURLWithPath: folder + "/memory/notes.md"))
    let graph = G(sessions: [], documents: [doc(folder + "/CLAUDE.md", "[notes](memory/notes.md)"), doc(folder + "/memory/notes.md")],
                  home: home)
    #expect(relations(graph, G.documentID(folder + "/CLAUDE.md")) == ["links to doc:\(folder)/memory/notes.md"])
}

@Test func touchedFilesAppearOnlyWhenRequested() {
    let documents = [doc("/work/compiler/AGENTS.md", kind: .instruction)]
    let touched = ["aaaa": ["/work/compiler/Sources/Lexer.swift", "/work/compiler/AGENTS.md"]]
    let plain = G(sessions: sessions, documents: documents, home: home)
    #expect(!plain.nodes.contains { $0.kind == .file })
    let withFiles = G(sessions: sessions, documents: documents, touched: touched, home: home)
    #expect(relations(withFiles, G.sessionID("aaaa")).isSuperset(of: [
        "touched file:/work/compiler/Sources/Lexer.swift", "touched doc:/work/compiler/AGENTS.md",
    ]))
}

@Test func localGraphIsTheSeedsPlusOneHop() {
    let graph = G(sessions: sessions, documents: [doc("/work/compiler/AGENTS.md", kind: .instruction)], home: home)
    let local = graph.local(around: [G.sessionID("bbbb")])
    #expect(Set(local.nodes.map(\.id)) == [G.sessionID("bbbb"), G.sessionID("aaaa"), G.projectID("/work/compiler")])
    #expect(local.edges.count == 3)
}

@Test func layoutComesToRestAndStops() {
    let count = 80
    var springs: [(Int, Int)] = (1..<60).map { ($0, $0 / 4) }
    springs += (60..<count).map { ($0, 60) }
    var layout = RaphaelGraphLayout(count: count, springs: springs)
    var ticks = 0
    while !layout.isAtRest && ticks < 2_000 { layout.tick(); ticks += 1 }
    #expect(layout.isAtRest)
    #expect(ticks < 600)
    #expect(layout.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })
    func distance(_ a: Int, _ b: Int) -> Double {
        let d = layout.positions[a] - layout.positions[b]
        return (d * d).sum().squareRoot()
    }
    let linked = springs.map { distance($0.0, $0.1) }.reduce(0, +) / Double(springs.count)
    let pairs = (0..<count).flatMap { a in (0..<a).map { distance(a, $0) } }
    #expect(linked < 0.4 * pairs.reduce(0, +) / Double(pairs.count))

    layout.pinned = [5: SIMD2(400, 0)]
    layout.reheat(to: 0.3)
    for _ in 0..<50 { layout.tick() }
    #expect(layout.positions[5] == SIMD2(400, 0))
    #expect(!layout.isAtRest)
    layout.pinned = [:]
    ticks = 0
    while !layout.isAtRest && ticks < 2_000 { layout.tick(); ticks += 1 }
    #expect(layout.isAtRest)
}

@Test func relatedReadsTheIndexesAndPrintsOneLinePerNeighbour() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("raphael-graph-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    var db: OpaquePointer?
    sqlite3_open(root.appendingPathComponent("index.db").path, &db)
    sqlite3_exec(db, """
    CREATE TABLE session_meta (session_id TEXT PRIMARY KEY, source TEXT, path TEXT, start_ts INTEGER, end_ts INTEGER,
      cwd TEXT, repo TEXT, title TEXT, custom_title TEXT, is_housekeeping INTEGER DEFAULT 0,
      parent_session_id TEXT, subagent_type TEXT);
    INSERT INTO session_meta VALUES('aaaa1111parser', 'codex', '/logs/rollout-x-1234.jsonl', 1, 2, '/work/compiler', 'compiler', 'Fix the parser', NULL, 0, NULL, NULL);
    INSERT INTO session_meta VALUES('bbbb2222child', 'codex', '/logs/child.jsonl', 1, 2, '/work/compiler', NULL, 'Child', 'Explore lexer', 0, '1234', NULL);
    INSERT INTO session_meta VALUES('cccc3333guard', 'codex', '/logs/g.jsonl', 1, 2, '/work/compiler', NULL, 'Assess', NULL, 0, '1234', 'guardian');
    """, nil, nil, nil)
    sqlite3_close(db)
    sqlite3_open(root.appendingPathComponent("memories.sqlite").path, &db)
    sqlite3_exec(db, """
    CREATE TABLE personal_passages(id INTEGER PRIMARY KEY, root TEXT, path TEXT, first_line INTEGER, last_line INTEGER,
      title TEXT, body TEXT, kind TEXT, source TEXT, modified REAL);
    INSERT INTO personal_passages VALUES(1, '/work', '/work/compiler/AGENTS.md', 1, 9, 'Parser rules', 'See [env](.env).', 'Instruction', 'Codex', 0);
    INSERT INTO personal_passages VALUES(2, '/work', '/work/compiler/.env', 1, 2, 'Env', 'x', 'Memory', 'Claude', 0);
    """, nil, nil, nil)
    sqlite3_close(db)

    let service = ContextService(paths: RaphaelPaths(root: root))
    let lines = try service.related(id: "s:aaaa1111").split(separator: "\n").map(String.init)
    #expect(lines == [
        "[/work/compiler] project — compiler · in project",
        "[s:bbbb2222chil] session · codex — Explore lexer · parent of",
    ])
    let project = try service.related(id: "/work/compiler").split(separator: "\n").map(String.init)
    #expect(project.contains("[/work/compiler/AGENTS.md:1] instruction — Parser rules · contains"))
    #expect(!project.contains { $0.contains("guard") || $0.contains(".env") })
    #expect(throws: ContextError.self) { try service.related(id: "s:zzzz") }
}
