import SwiftUI
import AppKit
import SQLite3

/// Renders the actual new view against generated fixtures. No private source
/// files, screens, user defaults, or live conversations enter this harness.
@main
struct PersonalSearchRenderCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            do { try await checkAndRender(); exit(0) }
            catch { fputs("Personal Search render failed: \(error)\n", stderr); exit(1) }
        }
        app.run()
    }

    @MainActor
    static func checkAndRender() async throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let output = URL(fileURLWithPath: arguments.first ?? "/tmp/personal-search-preview")
        let project = output.appendingPathComponent("example-project")
        let memory = project.appendingPathComponent("memory")
        try FileManager.default.createDirectory(at: memory, withIntermediateDirectories: true)
        try "# Memory retrieval\nA local search index should preserve original source evidence.\n\n## Evaluation first\nCompare keyword and semantic retrieval on questions with known answers.\n".write(to: memory.appendingPathComponent("retrieval.md"), atomically: true, encoding: .utf8)
        try "# Search conventions\nKeep original conversations and derived memories distinguishable. See [retrieval notes](memory/retrieval.md).\n\n## Evidence\nUse source citations when preparing context for another agent.\n".write(to: project.appendingPathComponent("CLAUDE.md"), atomically: true, encoding: .utf8)
        let defaults = UserDefaults(suiteName: "PersonalSearchRender-\(UUID().uuidString)")!
        let library = PersonalSearchLibrary(indexURL: output.appendingPathComponent("preview.sqlite"), defaults: defaults)
        library.roots = [PersonalSearchRoot(path: project.path, name: "Example research project", mode: .agentFiles)]
        await library.refresh()
        library.conversations = [PersonalSearchRecord(id: "example-session-1", kind: .conversation,
            title: "Example: choosing a local memory architecture", source: "Claude", path: "/example/claude/session.jsonl",
            line: nil, endLine: nil, modified: Date(timeIntervalSince1970: 1_793_664_000),
            excerpt: "Discussing source evidence, local indexing, and search quality.",
            text: "[user · example-event-1]\nCan we search our project memories across tools?\n\n[assistant · example-event-2]\nStart by preserving the original sources and measuring retrieval quality.")]
        library.conversations[0].sessionID = "0123456789abcdef0123456789abcdef"
        library.conversations[0].project = "/example/ingest-service"
        library.sessionCount = 1
        library.liveAgents = [PersonalLiveAgent(id: "live-1", name: "Claude", project: "notch-app"),
                              PersonalLiveAgent(id: "live-2", name: "Codex", project: "ingest-service")]
        library.projects = [PersonalProject(path: project.path, name: "example-project", count: 1),
                            PersonalProject(path: "/example/website", name: "website", count: 9)]
        library.conversationSources = [
            PersonalConversationSource(id: "claude", name: "Claude", count: 1, metadataOnlyCount: 0, enabled: true),
            PersonalConversationSource(id: "cursor", name: "Cursor / Cursor CLI", count: 3, metadataOnlyCount: 1, enabled: true)
        ]
        var checkCount = 0
        func require(_ valid: Bool, _ message: String) throws {
            checkCount += 1
            if !valid { throw PersonalMemoryIndexChecksFailure(message: message) }
        }
        func unwrap<T>(_ value: T?, _ message: String) throws -> T {
            try require(value != nil, message)
            return value!
        }
        try checkWing(require: require)
        try checkSourceLine(require: require)
        try require(library.scope == .all, "The only workspace starts with Everything")
        try require(library.query.isEmpty, "The workspace starts with one empty query")
        try require(library.sourceFilter == "All sources", "The workspace starts with all sources")
        try require(library.selectedID == nil && library.selection == nil, "Opening the library must not select and expose an arbitrary source")
        try require(library.conversationSources[1].searchableCount == 2, "Title-only Cursor records must not count as readable transcripts")
        let originalConversations = library.conversations
        library.conversations.append(PersonalSearchRecord(id: "newest-example", kind: .conversation,
            title: "Newest example", source: "Cursor / Cursor CLI", path: "/example/transcript.jsonl", line: nil, endLine: nil,
            modified: .distantFuture, excerpt: "A newer conversation", text: "Example evidence"))
        try require(library.results.first?.id == "newest-example", "Recently updated must order conversations and memory files together by date")
        library.conversations = originalConversations
        try require(library.memories.count == 4, "Generated fixture should yield four passages")
        library.scope = .instructions
        try require(library.results.count == 2 && library.results.allSatisfy { $0.kind == .instruction }, "Instruction filter must exclude memories and conversations")
        library.scope = .conversations
        try require(library.results.count == 1, "Conversation filter must exclude memory files")
        library.scope = .memories
        try require(library.results.count == 2, "Memory filter must exclude instructions")
        library.scope = .all
        library.sourceFilter = "Claude"
        try require(library.results.count == 1, "Source filter must apply across result kinds")
        library.sourceFilter = "All sources"
        let indexedProject = try unwrap(library.memories.first { $0.path.hasSuffix("/CLAUDE.md") }, "The fixture indexes CLAUDE.md")
        library.projectFilter = URL(fileURLWithPath: indexedProject.path).deletingLastPathComponent().path
        try require(library.results.count == 4 && library.results.allSatisfy { $0.kind != .conversation },
                    "A project filter keeps the files inside that folder and drops sessions that ran elsewhere")
        library.projectFilter = nil
        library.presentation = .timeline
        try require(zip(library.results, library.results.dropFirst()).allSatisfy { $0.modified >= $1.modified }, "Timeline is ordered by recorded modification")
        library.presentation = .results
        library.selectedID = library.memories.first?.id
        let selected = library.selection!
        try require(selected.contextPacket.contains(selected.path) && selected.contextPacket.contains(selected.text), "Copied context must include its exact source and evidence")
        library.scope = .conversations
        library.reconcileSelection()
        try require(library.selection?.kind == .conversation, "Changing scope cannot leave a hidden passage selected")
        library.scope = .all
        library.selectedID = library.memories.first?.id

        // Conversations is a type filter: one query/source/presentation survives every change.
        let conversation = library.conversations[0]
        library.query = "architecture"
        library.sourceFilter = "Claude"
        library.presentation = .timeline
        library.selectedID = conversation.id
        library.selectScope(.conversations)
        try require(library.scope == .conversations && library.results.allSatisfy { $0.kind == .conversation }, "Conversations must only narrow the shared result list")
        try require(library.query == "architecture" && library.sourceFilter == "Claude" && library.presentation == .timeline, "The conversation filter must keep the current query, source, and presentation")
        library.selectScope(.all)
        try require(library.query == "architecture" && library.selection?.id == conversation.id, "Everything must keep the same query and still-visible conversation")
        library.selectScope(.conversations)
        library.query = "edited shared query"
        library.selectScope(.all)
        try require(library.query == "edited shared query", "Editing a query inside Conversations must update the same query used by Everything")
        library.query = "architecture"
        library.selectScope(.instructions)
        try require(library.query == "architecture" && library.sourceFilter == "Claude" && library.presentation == .timeline, "Instruction filtering must preserve the same search state")
        library.selectScope(.conversations)
        try require(library.query == "architecture" && library.selection?.id == conversation.id, "Returning to Conversations must use the current shared query")
        library.revealEvidence(conversation, query: "local")
        try require(library.scope == .all && library.query == "local" && library.selection?.id == conversation.id && library.presentation == .results, "A quick conversation result must open inside Everything and retain its query")
        library.revealConversation(conversation)
        try require(library.query.isEmpty && library.scope == .all && library.selection?.id == conversation.id, "Activity links must reveal their conversation in the single workspace")
        library.selectScope(.instructions)
        try require(library.scope == .instructions && library.results.allSatisfy { $0.kind == .instruction }, "Instruction filtering must agree with its sidebar state")
        library.selectScope(.all)
        library.query = ""
        library.sourceFilter = "All sources"
        library.selectedID = library.memories.first?.id

        let originalMemories = library.memories
        let remembered = library.memories[0]
        library.revealEvidence(remembered, query: "source evidence")
        library.memories = []
        library.reconcileSelection()
        try require(library.selectedID == remembered.id, "A slower memory query must not let conversation results replace a pending source handoff")
        library.memories = originalMemories
        library.reconcileSelection()
        try require(library.selection?.id == remembered.id, "The handoff passage must reappear when its retrieval population arrives")

        let quickMemories = library.memories
        let quickConversations = library.conversations
        for index in 0..<12 {
            library.conversations.append(PersonalSearchRecord(id: "quick-example-\(index)", kind: .conversation,
                title: "Example quick result \(index)", source: "Codex", path: "/example/quick-\(index).jsonl",
                line: nil, endLine: nil, modified: .distantFuture, excerpt: "Example source", text: "Example evidence"))
        }
        try require(library.quickResults.count == 8, "Quick search must show a bounded result list")
        library.selectedID = nil
        library.moveQuickSelection(1)
        try require(library.selectedID == library.quickResults.first?.id, "Down must select the first quick result")
        library.moveQuickSelection(-1)
        try require(library.selectedID == library.quickResults.first?.id, "Up at the first result must remain in bounds")
        library.moveQuickSelection(100)
        try require(library.selectedID == library.quickResults.last?.id, "Keyboard selection must clamp to the last visible result")
        library.reconcileQuickSelection()
        try require(library.selectedID == library.quickResults.last?.id, "Unchanged quick results must preserve keyboard selection")
        library.memories = []
        library.conversations = []
        library.reconcileQuickSelection()
        try require(library.selectedID == nil, "An empty quick search must clear its selection")
        library.memories = quickMemories
        library.conversations = quickConversations
        let quickEvidence = library.memories[0]
        library.revealEvidence(quickEvidence, query: "source evidence")
        try require(library.scope == .all && library.query == "source evidence" && library.selection?.id == quickEvidence.id,
                    "A quick memory result must reveal its original source in Search")
        library.revealEvidence(conversation, query: "local")
        try require(library.scope == .all && library.query == "local" && library.selection?.id == conversation.id,
                    "A quick conversation must open the full shared reader")
        library.query = ""
        library.scope = .all
        library.sourceFilter = "All sources"
        library.selectedID = library.memories.first?.id

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        var readerScopes: Set<PersonalSearchLibrary.Scope> = []
        let graphStore = try writeGraphFixture(output, project: realPath(project.path), memories: output.appendingPathComponent("preview.sqlite"))
        try await checkGraph(graphStore, require: require)
        let host = NSHostingView(rootView: PersonalSearchView(library: library, conversationDetail: { _ in
            readerScopes.insert(library.scope)
            return AnyView(Text("Example full conversation reader").frame(maxWidth: .infinity, maxHeight: .infinity))
        }, canResume: { _ in true }, shareTargets: SessionShare.Target.allCases)
            .environment(\.raphaelGraphStore, graphStore)
            .frame(width: width, height: height))
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)

        library.selectScope(.all)
        library.sourceFilter = "All sources"
        library.query = "evidence"
        library.presentation = .results
        library.selectedID = conversation.id
        try await Task.sleep(nanoseconds: 4_500_000_000)
        let bitmap = try snapshot(host, to: output.appendingPathComponent("graphite-results.png"))
        let list = CGRect(x: sidebar + 1, y: 100, width: listWidth - 2, height: 600)
        let inspector = CGRect(x: width - inspectorWidth + 1, y: 0, width: inspectorWidth - 1, height: height)
        try requireColour(bitmap, x: 20, y: 760, near: Graphite.deepest, "The sidebar is the deepest graphite", require)
        try requireColour(bitmap, x: Int(sidebar) + Int(listWidth) / 2, y: 790, near: Graphite.window, "The result list sits on the window graphite", require)
        try require(pixels(bitmap, in: list, near: Graphite.card, tolerance: 0.01) > 2_000,
                    "The selected result is raised onto the card graphite")
        try require(pixels(bitmap, in: CGRect(x: sidebar, y: 50, width: 3, height: 700), near: RaphaelIdentity.accentNS) > 20,
                    "The selected result carries the accent leading edge")
        try require(pixels(bitmap, in: list, near: blend(RaphaelIdentity.accentNS, 0.24, over: Graphite.window), tolerance: 0.03) > 20,
                    "Matched words sit on the accent at 24%")
        try require(pixels(bitmap, in: CGRect(x: 0, y: 0, width: sidebar, height: 120), near: NSColor(srgbRed: RaphaelWing.gold.red, green: RaphaelWing.gold.green, blue: RaphaelWing.gold.blue, alpha: 1)) > 20,
                    "The sidebar carries the gold wing mark")
        try require(pixels(bitmap, in: inspector, near: Graphite.deepest, tolerance: 0.01) > 40_000,
                    "The inspector draws the connections card on the deepest graphite")
        try require(pixels(bitmap, in: inspector, near: RaphaelIdentity.accentNS, tolerance: 0.12) > 10,
                    "The current node is ringed in the accent")
        try require(pixels(bitmap, in: inspector, near: RaphaelIdentity.agentColorNS("claude"), tolerance: 0.06) > 10,
                    "Graph nodes take their agent's colour")
        try require(pixels(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height), near: NSColor(hex: 0x9c2d1a), tolerance: 0.06) == 0
                        && pixels(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height), near: NSColor(hex: 0xe8dabb), tolerance: 0.04) == 0,
                    "No workshop vermilion or parchment remains")

        for (name, scope, presentation) in [
            ("memory", PersonalSearchLibrary.Scope.all, PersonalSearchLibrary.Presentation.results),
            ("graph", .all, .graph),
            ("timeline", .all, .timeline),
            ("conversations", .conversations, .results),
            ("everything-conversation", .all, .results)
        ] {
            library.selectScope(scope)
            library.query = ""
            library.sourceFilter = "All sources"
            library.selectedID = (scope == .conversations || name == "everything-conversation") ? conversation.id : library.memories.first?.id
            library.presentation = presentation
            try await Task.sleep(nanoseconds: presentation == .graph ? 4_000_000_000 : 2_000_000_000)
            try snapshot(host, to: output.appendingPathComponent("\(name).png"))
        }
        let prompt = SessionShare.prompt(sessionID: try unwrap(conversation.sessionID, "The fixture conversation carries its session id"))
        try require(prompt.contains("\"s:0123456789ab\"") && prompt.contains("session_context") && !prompt.contains("0123456789abc"),
                    "The share prompt names the short session id and the session_context tool")
        try require(!prompt.contains("search our project memories") && !prompt.contains(conversation.title),
                    "The share prompt carries no conversation text")
        try require(readerScopes.contains(.all) && readerScopes.contains(.conversations),
                    "The same full conversation reader must render under Everything and the Conversations filter")
        library.query = ""
        library.sourceFilter = "All sources"
        let quickView = RaphaelQuickSearchView(library: library, onOpen: { _ in }, onOpenLibrary: {}, onSources: {}, onDismiss: {})
            .environment(\.colorScheme, .dark).background(Surface.window).fixedSize()
        let quickHost = NSHostingView(rootView: quickView)
        let quickSize = quickHost.fittingSize
        try require(quickSize.width == 620 && quickSize.height > 150 && quickSize.height < 800,
                    "Quick search must measure to a visible, bounded panel before it is shown")
        let quickWindow = NSWindow(contentRect: NSRect(origin: .zero, size: quickSize), styleMask: [.borderless], backing: .buffered, defer: false)
        quickWindow.contentView = quickHost
        quickHost.frame = NSRect(origin: .zero, size: quickSize)
        quickHost.appearance = NSAppearance(named: .darkAqua)
        try await Task.sleep(nanoseconds: 200_000_000)
        quickHost.layoutSubtreeIfNeeded()
        if let bitmap = quickHost.bitmapImageRepForCachingDisplay(in: quickHost.bounds) {
            quickHost.cacheDisplay(in: quickHost.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("quick-search-dark.png"))
        } else { throw PersonalMemoryIndexChecksFailure(message: "Quick search could not render") }

        library.memories = []
        library.conversations = []
        let emptyHost = NSHostingView(rootView: RaphaelQuickSearchView(library: library, onOpen: { _ in }, onOpenLibrary: {}, onSources: {}, onDismiss: {})
            .environment(\.colorScheme, .dark).background(Surface.window).fixedSize())
        let emptySize = emptyHost.fittingSize
        try require(emptySize.width == 620 && emptySize.height >= 200,
                    "A notch without indexed records must still show its search field and starting guidance")
        let emptyWindow = NSWindow(contentRect: NSRect(origin: .zero, size: emptySize), styleMask: [.borderless], backing: .buffered, defer: false)
        emptyWindow.contentView = emptyHost
        emptyHost.frame = NSRect(origin: .zero, size: emptySize)
        emptyHost.appearance = NSAppearance(named: .darkAqua)
        try await Task.sleep(nanoseconds: 200_000_000)
        emptyHost.layoutSubtreeIfNeeded()
        guard let emptyBitmap = emptyHost.bitmapImageRepForCachingDisplay(in: emptyHost.bounds) else {
            throw PersonalMemoryIndexChecksFailure(message: "Empty quick search could not render")
        }
        emptyHost.cacheDisplay(in: emptyHost.bounds, to: emptyBitmap)
        try emptyBitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("quick-search-empty-dark.png"))

        // Measure the real notch host, rather than only the standalone search view.
        let notchModel = QuotaStripModel(notchWidth: 180, notchHeight: 38)
        notchModel.contentMounted = true
        notchModel.expanded = true
        let notchHost = QuotaStripHostingView(rootView: QuotaStripRootView(model: notchModel,
            expandedContent: RaphaelQuickSearchView(library: library, onOpen: { _ in }, onOpenLibrary: {}, onSources: {}, onDismiss: {})))
        notchHost.sizingOptions = []
        let notchWindow = NSPanel(contentRect: NSRect(origin: .zero, size: notchModel.panelSize),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        notchWindow.contentView = notchHost
        notchHost.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        try require(notchModel.expandedContentSize.width == 620 && notchModel.expandedContentSize.height >= emptySize.height + 38,
                    "The actual notch host must replace its old 440x220 fallback with the full search content size")
        let emptyNotchHeight = notchModel.expandedContentSize.height
        library.memories = quickMemories
        library.conversations = quickConversations
        notchHost.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        try require(notchModel.expandedContentSize.width == 620 && notchModel.expandedContentSize.height > emptyNotchHeight,
                    "The notch frame must grow when recent results replace the empty guide")
        notchWindow.setContentSize(notchModel.panelSize)
        notchHost.frame = NSRect(origin: .zero, size: notchModel.panelSize)
        notchHost.layoutSubtreeIfNeeded()
        if let bitmap = notchHost.bitmapImageRepForCachingDisplay(in: notchHost.bounds) {
            notchHost.cacheDisplay(in: notchHost.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("notch-host-dark.png"))
        } else { throw PersonalMemoryIndexChecksFailure(message: "Notch host could not render") }

        // Exercise the real asynchronous memory search after render tasks have settled.
        library.query = "\"semantic retrieval\""
        await library.searchMemory()
        try require(library.memories.count == 1 && library.memories[0].title == "Evaluation first", "Search state must publish the matching original passage")
        print("Personal Search: \(checkCount) view-model and render checks passed; 9 native view renders written to \(output.path)")
    }

    /// Agents record `getcwd()`, which keeps the `/private` prefix that `URL` drops.
    static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Fictional sessions in the example project, written to a throwaway index.
    static func writeGraphFixture(_ output: URL, project: String, memories: URL) throws -> RaphaelGraphStore {
        let index = output.appendingPathComponent("graph-index.db")
        try? FileManager.default.removeItem(at: index)
        var db: OpaquePointer?
        guard sqlite3_open(index.path, &db) == SQLITE_OK else { throw PersonalMemoryIndexChecksFailure(message: "Could not create graph fixture") }
        defer { sqlite3_close(db) }
        var rows = [
            "('0123456789abcdef0123456789abcdef', 'claude', '/example/claude/parent-1.jsonl', 'Example: choosing a local memory architecture', '\(project)', NULL, 0, NULL)",
            "('example-codex-1', 'codex', '/example/codex/rollout-a.jsonl', 'Example: index migration', '\(project)', NULL, 0, NULL)",
            "('example-codex-2', 'codex', '/example/codex/rollout-b.jsonl', 'Example: retrieval benchmark', '\(project)', NULL, 0, NULL)",
            "('example-sub-1', 'claude', '/example/claude/parent-1/subagents/agent-1.jsonl', 'Example: explore tokenizer', '\(project)', 'parent-1', 0, NULL)",
            "('example-sub-2', 'claude', '/example/claude/parent-1/subagents/agent-2.jsonl', 'Example: read index schema', '\(project)', 'parent-1', 0, NULL)",
            "('example-guard', 'codex', '/example/codex/g.jsonl', 'Example guardian review', '\(project)', 'rollout-a', 0, 'guardian')",
        ]
        for i in 0..<9 {
            rows.append("('example-web-\(i)', '\(i % 3 == 0 ? "claude" : "codex")', '/example/web/s\(i).jsonl', 'Example: website pass \(i + 1)', '/example/website', NULL, 0, NULL)")
        }
        for i in 0..<4 {
            rows.append("('example-paper-\(i)', 'cursor', '/example/paper/s\(i).jsonl', 'Example: paper draft \(i + 1)', '/example/paper', NULL, 0, NULL)")
        }
        let sql = """
        CREATE TABLE session_meta (session_id TEXT PRIMARY KEY, source TEXT, path TEXT, title TEXT, cwd TEXT,
          parent_session_id TEXT, is_housekeeping INTEGER, subagent_type TEXT, repo TEXT, custom_title TEXT,
          start_ts INTEGER, end_ts INTEGER);
        INSERT INTO session_meta(session_id, source, path, title, cwd, parent_session_id, is_housekeeping, subagent_type) VALUES
        \(rows.joined(separator: ",\n"));
        """
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw PersonalMemoryIndexChecksFailure(message: "Graph fixture: \(String(cString: sqlite3_errmsg(db)))")
        }
        return RaphaelGraphStore(sessions: index, memories: memories)
    }

    @MainActor
    static func checkGraph(_ store: RaphaelGraphStore, require: (Bool, String) throws -> Void) async throws {
        let facts = try RaphaelGraphFacts.load(store, includeFiles: false)
        let graph = facts.graph
        try require(graph.node(RaphaelGraph.sessionID("example-guard")) == nil, "Guardian sessions stay out of the graph")
        try require(graph.neighbours(of: RaphaelGraph.sessionID("example-sub-1")).contains { $0.relation == "subagent of" },
                    "A subagent joins its recorded parent")
        try require(graph.edges.contains { $0.kind == .linksTo }, "A Markdown link between indexed files is an edge")
        try require(graph.edges.filter { $0.kind == .inProject && $0.from.hasPrefix("doc:") }.count == 2,
                    "Indexed files inside the project folder join that project")
        let simulation = RaphaelGraphSimulation()
        simulation.show(graph)
        let started = Date()
        while simulation.isRunning && Date().timeIntervalSince(started) < 10 { try await Task.sleep(nanoseconds: 50_000_000) }
        try require(!simulation.isRunning, "The layout must come to rest and stop")
        let rested = simulation.positions, ticks = simulation.ticks
        try await Task.sleep(nanoseconds: 300_000_000)
        try require(simulation.positions == rested && simulation.ticks == ticks, "A resting layout does no further work")
        let centre = RaphaelGraph.sessionID("0123456789abcdef0123456789abcdef")
        guard let local = RaphaelLocalGraph.layout(graph, around: centre) else {
            throw PersonalMemoryIndexChecksFailure(message: "The selected session must have a local graph")
        }
        try require(local.graph.nodes.contains { $0.kind == .project } && local.graph.nodes.contains { $0.id == RaphaelGraph.sessionID("example-codex-1") },
                    "The local graph shows the session's project and a sibling session in it")
        try require(local.graph.nodes.count <= 1 + RaphaelLocalGraph.neighbours + RaphaelLocalGraph.neighbours * RaphaelLocalGraph.siblings,
                    "The local graph stays bounded")
        try require(!local.graph.nodes.contains { $0.id.hasPrefix("session:example-web") }, "Sessions from other projects stay out of the local graph")
        print("Graph: \(graph.nodes.count) nodes, \(graph.edges.count) edges, at rest after \(ticks) ticks in \(String(format: "%.2f", Date().timeIntervalSince(started) - 0.3)) s")
    }

    @MainActor @discardableResult
    static func snapshot(_ host: NSView, to url: URL) throws -> NSBitmapImageRep {
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw PersonalMemoryIndexChecksFailure(message: "Could not allocate native render")
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw PersonalMemoryIndexChecksFailure(message: "Could not encode native render")
        }
        try png.write(to: url)
        return bitmap
    }

    static let width: CGFloat = 1360, height: CGFloat = 800
    static let sidebar = PersonalSearchView.sidebarWidth, listWidth = PersonalSearchView.listWidth
    static let inspectorWidth = PersonalSearchView.inspectorWidth

    /// Points are in the 1360x800 window, top-left origin; the bitmap may be at 2x.
    /// `colorAt` labels its result generically but returns the bitmap's own components,
    /// so targets are converted into the bitmap's colour space before comparing.
    static func colour(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> NSColor? {
        let scale = bitmap.pixelsWide / Int(width)
        return bitmap.colorAt(x: x * scale, y: y * scale)
    }

    static func blend(_ top: NSColor, _ alpha: CGFloat, over bottom: NSColor) -> NSColor {
        let t = top.usingColorSpace(.sRGB)!, b = bottom.usingColorSpace(.sRGB)!
        return NSColor(srgbRed: t.redComponent * alpha + b.redComponent * (1 - alpha),
                       green: t.greenComponent * alpha + b.greenComponent * (1 - alpha),
                       blue: t.blueComponent * alpha + b.blueComponent * (1 - alpha), alpha: 1)
    }

    static func distance(_ found: NSColor, _ target: NSColor, in bitmap: NSBitmapImageRep) -> CGFloat {
        let t = target.usingColorSpace(bitmap.colorSpace)!
        return max(abs(found.redComponent - t.redComponent), abs(found.greenComponent - t.greenComponent), abs(found.blueComponent - t.blueComponent))
    }

    static func requireColour(_ bitmap: NSBitmapImageRep, x: Int, y: Int, near target: NSColor, _ message: String,
                              _ require: (Bool, String) throws -> Void) throws {
        let found = colour(bitmap, x: x, y: y)
        try require(found.map { distance($0, target, in: bitmap) < 0.02 } ?? false, "\(message) (found \(found.map { "\($0)" } ?? "nothing"))")
    }

    static func pixels(_ bitmap: NSBitmapImageRep, in rect: CGRect, near target: NSColor, tolerance: CGFloat = 0.08) -> Int {
        var count = 0
        for y in Int(rect.minY)..<Int(rect.maxY) {
            for x in Int(rect.minX)..<Int(rect.maxX) {
                if let found = colour(bitmap, x: x, y: y), distance(found, target, in: bitmap) < tolerance { count += 1 }
            }
        }
        return count
    }

    static func checkWing(require: (Bool, String) throws -> Void) throws {
        let tile = CGRect(x: 0, y: 0, width: 100, height: 100)
        let wing = RaphaelWing.path(in: tile, pixels: 100).boundingBoxOfPath
        try require(tile.insetBy(dx: 8, dy: 8).contains(wing) && wing.width > 50 && wing.height > 50,
                    "The wing fills its tile inside an 8-unit margin (\(wing))")
        var feathers = 0, blade = 0
        RaphaelWing.path(in: tile, pixels: 100).applyWithBlock { _ in feathers += 1 }
        RaphaelWing.path(in: tile, pixels: 16).applyWithBlock { _ in blade += 1 }
        try require(blade < feathers, "At 24 pixels and below the wing drops to one blade (\(blade) vs \(feathers) elements)")
    }

    static func checkSourceLine(require: (Bool, String) throws -> Void) throws {
        let hash = String(repeating: "a1", count: 32)
        try require(SourceLine.text(path: "/Users/x/.codex/sessions/2026/12/08/rollout-1.jsonl", agent: "codex", project: "/Users/x/ingest-service",
                                    line: SourceLine.line(eventID: "\(hash)-0042", agent: "codex")) == "codex/2026/12/08 · line 42",
                    "A Codex transcript reads as its dated folder and the event's line")
        try require(SourceLine.text(path: "/Users/x/.claude/projects/-Users-x-ingest-service/abc.jsonl", agent: "claude",
                                    project: "/Users/x/ingest-service", line: nil) == "claude/ingest-service",
                    "A Claude transcript reads as its project when no line is known")
        try require(SourceLine.text(path: "/Users/x/ingest-service/AGENTS.md", agent: nil, project: nil, line: 9) == "ingest-service/AGENTS.md · line 9",
                    "A file reads as its folder and name, with its passage's first line")
        try require(SourceLine.line(eventID: "fixture-12", agent: "claude") == nil
                        && SourceLine.line(eventID: "\(hash)-0042", agent: "grok") == nil
                        && SourceLine.line(eventID: "\(hash)-0042-u", agent: "cursor") == 42,
                    "Only line-numbered event IDs from line-numbered agents yield a line")
    }

    struct PersonalMemoryIndexChecksFailure: Error { let message: String }
}
