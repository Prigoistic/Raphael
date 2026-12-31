import Foundation
import SQLite3
import Testing
@testable import RaphaelContext

private func exec(_ db: OpaquePointer?, _ sql: String) {
    var error: UnsafeMutablePointer<CChar>?
    if sqlite3_exec(db, sql, nil, nil, &error) != SQLITE_OK {
        Issue.record("SQL failed: \(error.map { String(cString: $0) } ?? "?")")
    }
}

private func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "''") + "'" }

private func dialogueJSON(_ turns: [(String, String)], files: [String] = [], tools: [String: Int] = [:], omitted: Int = 0) -> String {
    let record = SessionDialogueRecord(
        turns: turns.enumerated().map { .init(id: "e\($0.offset)", role: $0.element.0, text: $0.element.1, at: nil) },
        omittedTurns: omitted, tools: tools, files: files)
    return String(decoding: try! JSONEncoder.sessionDialogue.encode(record), as: UTF8.self)
}

private struct Fixture {
    let root: URL
    var service: ContextService { ContextService(paths: RaphaelPaths(root: root)) }

    init() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("raphael-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var db: OpaquePointer?
        sqlite3_open(root.appendingPathComponent("index.db").path, &db)
        exec(db, """
        CREATE TABLE session_meta (session_id TEXT PRIMARY KEY, source TEXT, path TEXT, start_ts INTEGER, end_ts INTEGER,
          model TEXT, cwd TEXT, repo TEXT, title TEXT, custom_title TEXT, is_housekeeping INTEGER DEFAULT 0,
          messages INTEGER DEFAULT 0, parent_session_id TEXT, subagent_type TEXT);
        CREATE TABLE session_search (session_id TEXT PRIMARY KEY, source TEXT, text TEXT);
        CREATE VIRTUAL TABLE session_search_fts USING fts5(text, content='session_search', content_rowid='rowid');
        CREATE TRIGGER ai AFTER INSERT ON session_search BEGIN INSERT INTO session_search_fts(rowid, text) VALUES (new.rowid, new.text); END;
        CREATE TABLE session_dialogue (session_id TEXT PRIMARY KEY, source TEXT, mtime INTEGER, size INTEGER, updated_at INTEGER, record TEXT);
        """)
        let sessions: [(id: String, source: String, cwd: String, title: String, housekeeping: Int, subagent: String?, end: Int, text: String)] = [
            ("aaaa1111parser", "codex", "/work/compiler", "Fix the parser", 0, nil, 300, "parser bug in tokenizer; also add a regression test"),
            ("bbbb2222review", "claude", "/work/compiler", "Review parser change", 0, nil, 200, "review the parser diff"),
            ("cccc3333guard", "codex", "/work/compiler", "Assess request", 0, "guardian", 400, "parser approval assessment"),
            ("dddd4444house", "codex", "/work/other", "Heartbeat", 1, nil, 500, "parser housekeeping"),
            ("eeee5555notes", "codex", "/work/notes", "Garden notes", 0, nil, 100, "unrelated text"),
        ]
        for s in sessions {
            exec(db, """
            INSERT INTO session_meta VALUES(\(quote(s.id)), \(quote(s.source)), \(quote("/logs/\(s.id).jsonl")), \(s.end - 50), \(s.end),
              'gpt', \(quote(s.cwd)), NULL, \(quote(s.title)), NULL, \(s.housekeeping), 4, NULL, \(s.subagent.map(quote) ?? "NULL"));
            INSERT INTO session_search(session_id, source, text) VALUES(\(quote(s.id)), \(quote(s.source)), \(quote(s.text)));
            """)
        }
        exec(db, """
        INSERT INTO session_dialogue VALUES('aaaa1111parser', 'codex', 0, 0, 0, \(quote(dialogueJSON([
            ("user", "Please fix the parser crash on empty input."),
            ("assistant", "Found it: the tokenizer reads past the end."),
            ("user", "Also add a regression test."),
            ("assistant", "Added testEmptyInput and the fix passes."),
        ], files: ["/work/compiler/Sources/Tokenizer.swift"], tools: ["apply_patch": 3, "shell": 5]))));
        """)
        sqlite3_close(db)

        sqlite3_open(root.appendingPathComponent("memories.sqlite").path, &db)
        exec(db, """
        CREATE TABLE personal_passages(id INTEGER PRIMARY KEY, root TEXT, path TEXT, first_line INTEGER, last_line INTEGER,
          title TEXT, body TEXT, kind TEXT, source TEXT, modified REAL);
        CREATE VIRTUAL TABLE personal_fts USING fts5(title,body,path, content='personal_passages', content_rowid='id');
        CREATE TRIGGER pi AFTER INSERT ON personal_passages BEGIN
          INSERT INTO personal_fts(rowid,title,body,path) VALUES(new.id,new.title,new.body,new.path); END;
        INSERT INTO personal_passages VALUES(1, '/work', '/work/compiler/AGENTS.md', 1, 9, 'Parser rules', 'Always fuzz the parser before release.', 'Instruction', 'Codex instructions', 0);
        INSERT INTO personal_passages VALUES(2, '/work', '/home/.claude/memory/parser.md', 1, 4, 'Parser memory', 'The parser owner prefers small diffs.', 'Memory', 'Claude memories', 0);
        INSERT INTO personal_passages VALUES(3, '/work', '/work/.env', 1, 2, 'Parser env', 'parser token here', 'Memory', 'Claude memories', 0);
        """)
        sqlite3_close(db)
    }
}

@Test func searchSkipsHousekeepingAndGuardianSessions() async throws {
    let out = try await Fixture().service.search("parser", kind: .conversations)
    #expect(out.contains("[s:aaaa1111pars]"))
    #expect(out.contains("[s:bbbb2222revi]"))
    #expect(!out.contains("cccc3333"))
    #expect(!out.contains("dddd4444"))
}

@Test func searchPrefersTheMatchingDialogueTurnAsSnippet() async throws {
    let out = try await Fixture().service.search("regression test", kind: .conversations)
    #expect(out.contains("user: Also add a regression test."))
}

@Test func searchFiltersByAgentAndProject() async throws {
    let service = Fixture().service
    let claude = try await service.search("parser", kind: .conversations, agent: "claude")
    #expect(claude.contains("bbbb2222") && !claude.contains("aaaa1111"))
    let notes = try service.recent(project: "/work/notes")
    #expect(notes.contains("eeee5555") && !notes.contains("aaaa1111"))
}

@Test func memorySearchWithholdsDeniedPaths() async throws {
    let out = try await Fixture().service.search("parser", kind: .all)
    #expect(out.contains("[/work/compiler/AGENTS.md:1] instruction"))
    #expect(out.contains("[/home/.claude/memory/parser.md:1] memory"))
    #expect(!out.contains(".env"))
    let instructions = try await Fixture().service.search("parser", kind: .instructions)
    #expect(instructions.contains("AGENTS.md") && !instructions.contains("parser.md"))
}

@Test func searchJSONListsHitsWithOpenURLs() async throws {
    let json = try await Fixture().service.searchJSON("parser", kind: .all)
    let hits = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
    let allowed: Set<String> = ["kind", "id", "title", "snippet", "agent", "project", "date", "open"]
    #expect(hits.allSatisfy { Set($0.keys).isSubset(of: allowed) && $0["open"] is String && $0["snippet"] is String })
    #expect(hits.compactMap { $0["id"] as? String }.sorted() == [
        "/home/.claude/memory/parser.md:1", "/work/compiler/AGENTS.md:1", "aaaa1111parser", "bbbb2222review",
    ])

    let conversation = try #require(hits.first { $0["id"] as? String == "aaaa1111parser" })
    #expect(conversation["kind"] as? String == "conversation")
    #expect(conversation["title"] as? String == "Fix the parser")
    #expect(conversation["agent"] as? String == "codex")
    #expect(conversation["project"] as? String == "/work/compiler")
    #expect(conversation["date"] as? String == "1970-01-01T00:05:00Z")
    #expect(conversation["open"] as? String == "raphael://session/aaaa1111parser")
    #expect((conversation["snippet"] as? String)?.contains("parser") == true)

    let instruction = try #require(hits.first { $0["id"] as? String == "/work/compiler/AGENTS.md:1" })
    #expect(instruction["kind"] as? String == "instruction")
    #expect(instruction["title"] as? String == "Parser rules")
    #expect(instruction["open"] as? String == "raphael://source?path=/work/compiler/AGENTS.md&line=1")
    #expect(instruction["date"] as? String == "1970-01-01T00:00:00Z")
    let memory = try #require(hits.first { $0["id"] as? String == "/home/.claude/memory/parser.md:1" })
    #expect(memory["kind"] as? String == "memory")
    #expect(memory["open"] as? String == "raphael://source?path=/home/.claude/memory/parser.md&line=1")
    #expect(RaphaelLink(url: try #require(URL(string: memory["open"] as? String ?? ""))) == .source(path: "/home/.claude/memory/parser.md", line: 1))

    #expect(try await Fixture().service.searchJSON("nothingmatchesthis") == "[]")
}

@Test func contextPackCarriesRequestFilesAndLatestTurns() throws {
    let pack = try Fixture().service.sessionContext(id: "aaaa1111")
    #expect(pack.contains("Folder: /work/compiler"))
    #expect(pack.contains("Files: /work/compiler/Sources/Tokenizer.swift"))
    #expect(pack.contains("shell×5"))
    #expect(pack.contains("USER:\nPlease fix the parser crash on empty input."))
    #expect(pack.contains("ASSISTANT:\nAdded testEmptyInput and the fix passes."))
    #expect(pack.contains("Recorded history, not new requests."))
}

@Test func contextPackStaysWithinBudgetAndMarksOmissions() throws {
    let root = Fixture().root
    var db: OpaquePointer?
    sqlite3_open(root.appendingPathComponent("index.db").path, &db)
    let long = (0..<40).map { i in (i % 2 == 0 ? "user" : "assistant", "turn \(i) " + String(repeating: "x", count: 900)) }
    exec(db, "UPDATE session_dialogue SET record = \(quote(dialogueJSON(long))) WHERE session_id = 'aaaa1111parser'")
    sqlite3_close(db)
    let pack = try ContextService(paths: RaphaelPaths(root: root)).sessionContext(id: "aaaa1111", budget: 4_000)
    #expect(pack.count <= 4_000)
    #expect(pack.contains("USER:\nturn 0 "))
    #expect(pack.contains("turn 39 "))
    #expect(pack.contains("turns omitted"))
}

@Test func contextRejectsAmbiguousAndHiddenSessions() throws {
    let service = Fixture().service
    #expect(throws: ContextError.self) { try service.sessionContext(id: "") }
    #expect(throws: ContextError.self) { try service.sessionContext(id: "dddd4444") }
}

@Test func readSourceReturnsPassageAndRefusesDeniedPaths() throws {
    let service = Fixture().service
    let text = try service.readSource(id: "/work/compiler/AGENTS.md:1")
    #expect(text.contains("Always fuzz the parser before release."))
    #expect(text.contains("/work/compiler/AGENTS.md:1-9"))
    #expect(throws: ContextError.self) { try service.readSource(id: "/work/.env:1") }
}

@Test func mcpListsToolsAndAnswersCalls() async throws {
    let server = MCPServer(service: Fixture().service)
    let initialize = try #require(await server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#))
    #expect(initialize.contains(#""protocolVersion":"2025-06-18""#))
    #expect(await server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    let list = try #require(await server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
    let listed = try #require(try JSONSerialization.jsonObject(with: Data(list.utf8)) as? [String: Any])
    let tools = try #require((listed["result"] as? [String: Any])?["tools"] as? [[String: Any]])
    for tool in tools {
        let hints = tool["annotations"] as? [String: Any]
        #expect(hints?["readOnlyHint"] as? Bool == true && hints?["destructiveHint"] as? Bool == false && hints?["openWorldHint"] as? Bool == false)
    }
    for name in ["search", "recent_sessions", "session_context", "read_source", "live_sessions"] {
        #expect(list.contains(#""name":"\#(name)""#))
    }
    let call = try #require(await server.handle(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"session_context","arguments":{"id":"s:aaaa1111"}}}"#))
    #expect(call.contains(#""isError":false"#) && call.contains("Tokenizer.swift"))
    let bad = try #require(await server.handle(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"session_context","arguments":{}}}"#))
    #expect(bad.contains(#""isError":true"#) && bad.contains("Missing id"))
}

@Test func installerUsesEachAgentsOwnMCPCommand() throws {
    let home = URL(fileURLWithPath: "/Users/u")
    let installer = Installer(executable: "/bin/raphael", dryRun: true, home: home)
    #expect(try installer.install("claude") == "would run: claude mcp add --scope user raphael -- /bin/raphael mcp\nwould write: /Users/u/.claude/commands/raphael.md")
    #expect(try installer.uninstall("codex") == "would run: codex mcp remove raphael\nwould remove: /Users/u/.codex/prompts/raphael.md\nwould remove: /Users/u/.codex/skills/raphael/SKILL.md")
    #expect(throws: ContextError.self) { try installer.install("vim") }
}

@Test func slashCommandIsWrittenForEachAgentAndRemovedAgain() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("raphael-home-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: home) }
    let installer = Installer(executable: "/bin/raphael", dryRun: false, home: home)
    let expected = ["claude": [".claude/commands/raphael.md"], "codex": [".codex/prompts/raphael.md", ".codex/skills/raphael/SKILL.md"]]
    for (target, paths) in expected {
        _ = try installer.writeSlashCommand(target)
        for path in paths {
            let text = try String(contentsOf: home.appendingPathComponent(path), encoding: .utf8)
            #expect(text.hasPrefix("---\n"))
            #expect(text.contains("$ARGUMENTS") == !path.hasSuffix("SKILL.md"))
            if path.hasSuffix("SKILL.md") { #expect(text.contains("name: raphael\n")) }
            for tool in ["search", "recent_sessions", "session_context", "read_source"] { #expect(text.contains("`\(tool)`")) }
        }
        _ = try installer.removeSlashCommand(target)
        for path in paths { #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent(path).path)) }
    }
    #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent(".codex/skills/raphael").path))
}

@Test func sharePromptNamesTheSessionAndToolButNoDialogue() async throws {
    let prompt = SessionShare.prompt(sessionID: "aaaa1111parser")
    #expect(prompt == "Continue from another agent's session recorded in Raphael. Call the raphael MCP tool session_context with id \"s:aaaa1111pars\" (if the tool is unavailable, run `raphael context s:aaaa1111pars`). Summarise where that session stands, then wait for my instructions.")
    let pack = try Fixture().service.sessionContext(id: "aaaa1111pars")
    #expect(pack.contains("Please fix the parser crash on empty input."))
    for text in ["Please fix the parser crash", "tokenizer", "Fix the parser", "regression test"] {
        #expect(!prompt.contains(text))
    }
    let listed = try await Fixture().service.search("parser", kind: .conversations)
    #expect(listed.contains("[\(SessionShare.reference("aaaa1111parser"))]"))
}

private func indexHandover(into root: URL) async throws -> URL {
    let project = root.appendingPathComponent("compiler")
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    try "## 2026-12-10 09:00 · parser · Fuzz the parser\nstatus: in-progress\n\n**State:** handoverStateUnique\n"
        .write(to: project.appendingPathComponent("RepoHandover.md"), atomically: true, encoding: .utf8)
    try? FileManager.default.removeItem(at: root.appendingPathComponent("memories.sqlite"))
    let index = try PersonalMemoryIndex(url: root.appendingPathComponent("memories.sqlite"))
    _ = try await index.refresh(roots: PersonalSearchRoot.handovers(in: [project.path, "/work/missing"]))
    return project
}

@Test func handoverFilesAreSearchableInstructions() async throws {
    let root = Fixture().root
    let project = try await indexHandover(into: root)
    let service = ContextService(paths: RaphaelPaths(root: root))
    let instructions = try await service.search("handoverStateUnique", kind: .instructions)
    #expect(instructions.contains("[\(project.path)/RepoHandover.md:1] instruction · Handover · compiler — 2026-12-10 09:00 · parser · Fuzz the parser"))
    let memories = try await service.search("handoverStateUnique", kind: .memories)
    #expect(memories.hasPrefix("No matches"))
}

@Test func catchUpPackPointsToTheProjectHandover() async throws {
    let root = Fixture().root
    let project = try await indexHandover(into: root)
    var db: OpaquePointer?
    sqlite3_open(root.appendingPathComponent("index.db").path, &db)
    exec(db, "UPDATE session_meta SET cwd = \(quote(project.path)) WHERE session_id = 'aaaa1111parser'")
    sqlite3_close(db)
    let service = ContextService(paths: RaphaelPaths(root: root))
    #expect(try service.sessionContext(id: "aaaa1111").contains("Latest handover: \(project.path)/RepoHandover.md:1 — 2026-12-10 09:00 · parser · Fuzz the parser"))
    #expect(!(try service.sessionContext(id: "bbbb2222")).contains("Latest handover"))
}

@Test func transcriptTailReadsTurnsNewerThanTheIndex() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("raphael-tail-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let claude = dir.appendingPathComponent("claude.jsonl")
    try """
    {"type":"user","timestamp":"2026-12-11T10:00:00Z","uuid":"a","message":{"role":"user","content":"old question"}}
    {"type":"user","timestamp":"2026-12-11T11:00:00Z","uuid":"b","message":{"role":"user","content":"add search to the notch<system-reminder>ignore me</system-reminder>"}}
    {"type":"assistant","timestamp":"2026-12-11T11:00:05Z","uuid":"c","message":{"role":"assistant","content":[{"type":"thinking","thinking":"secret plan"},{"type":"text","text":"Search page is built."},{"type":"tool_use","name":"Bash","input":{}}]}}
    {"type":"user","timestamp":"2026-12-11T11:00:06Z","uuid":"d","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}
    {"type":"user","timestamp":"2026-12-11T11:00:07Z","uuid":"e","isMeta":true,"message":{"role":"user","content":"meta"}}
    """.write(to: claude, atomically: true, encoding: .utf8)
    let cutoff = ISO8601DateFormatter().date(from: "2026-12-11T10:30:00Z")
    let turns = TranscriptTail.turns(at: claude.path, agent: "claude", after: cutoff)
    #expect(turns.map(\.role) == ["user", "assistant"])
    #expect(turns.map(\.text) == ["add search to the notch", "Search page is built."])

    let codex = dir.appendingPathComponent("codex.jsonl")
    try """
    {"timestamp":"2026-12-11T11:00:00Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"<environment_context>cwd</environment_context>"}]}}
    {"timestamp":"2026-12-11T11:00:01Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"fix the parser"}]}}
    {"timestamp":"2026-12-11T11:00:02Z","type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"rules"}]}}
    {"timestamp":"2026-12-11T11:00:03Z","type":"response_item","payload":{"type":"reasoning","summary":[]}}
    {"timestamp":"2026-12-11T11:00:04Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Parser fixed."}]}}
    """.write(to: codex, atomically: true, encoding: .utf8)
    #expect(TranscriptTail.turns(at: codex.path, agent: "codex", after: nil).map(\.text) == ["fix the parser", "Parser fixed."])
    #expect(TranscriptTail.turns(at: dir.appendingPathComponent("missing.jsonl").path, agent: "claude", after: nil).isEmpty)
}

@Test func setupFindsOnlyInstalledAgentsAndRejectsInvalidOptions() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(throws: ContextError.self) { try Installer.targets(for: [], path: folder.path) }
    try FileManager.default.createSymbolicLink(atPath: folder.path + "/codex", withDestinationPath: "/bin/sh")
    #expect(try Installer.targets(for: [], path: folder.path) == ["codex"])
    #expect(throws: ContextError.self) { try Installer.targets(for: ["--claude"], path: folder.path) }
    #expect(throws: ContextError.self) { try Installer.targets(for: ["--typo"], path: folder.path) }
    try FileManager.default.createSymbolicLink(atPath: folder.path + "/claude", withDestinationPath: "/bin/sh")
    #expect(try Installer.targets(for: [], path: folder.path) == ["claude", "codex"])
    #expect(try Installer.targets(for: ["--claude"], path: folder.path) == ["claude"])
}

@Test func setupAndRemovalPreserveUserEditedSkills() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let installer = Installer(executable: "/bin/raphael", dryRun: false, home: home)
    _ = try installer.writeSlashCommand("codex")
    let skill = home.appendingPathComponent(".codex/skills/raphael/SKILL.md")
    try "custom".write(to: skill, atomically: true, encoding: .utf8)
    _ = try installer.writeSlashCommand("codex")
    _ = try installer.removeSlashCommand("codex")
    #expect(try String(contentsOf: skill, encoding: .utf8) == "custom")
}

@Test func registrationPreservesHomebrewLinkForBareAndAbsoluteInvocation() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let link = folder.appendingPathComponent("raphael").path
    try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/bin/sh")
    #expect(try Installer.executablePath("raphael", path: "/usr/bin:" + folder.path) == link)
    #expect(try Installer.executablePath(link, path: "") == link)
}
