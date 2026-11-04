import SwiftUI
import AppKit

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
        let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/personal-search-preview")
        let project = output.appendingPathComponent("example-project")
        let memory = project.appendingPathComponent("memory")
        try FileManager.default.createDirectory(at: memory, withIntermediateDirectories: true)
        try "# Memory retrieval\nA local search index should preserve original source evidence.\n\n## Evaluation first\nCompare keyword and semantic retrieval on questions with known answers.\n".write(to: memory.appendingPathComponent("retrieval.md"), atomically: true, encoding: .utf8)
        try "# Search conventions\nKeep original conversations and derived memories distinguishable.\n\n## Evidence\nUse source citations when preparing context for another agent.\n".write(to: project.appendingPathComponent("CLAUDE.md"), atomically: true, encoding: .utf8)
        let defaults = UserDefaults(suiteName: "PersonalSearchRender-\(UUID().uuidString)")!
        let library = PersonalSearchLibrary(indexURL: output.appendingPathComponent("preview.sqlite"), defaults: defaults)
        library.roots = [PersonalSearchRoot(path: project.path, name: "Example research project", mode: .agentFiles)]
        await library.refresh()
        library.conversations = [PersonalSearchRecord(id: "example-session-1", kind: .conversation,
            title: "Example: choosing a local memory architecture", source: "Claude", path: "/example/claude/session.jsonl",
            line: nil, endLine: nil, modified: Date(timeIntervalSince1970: 1_793_664_000),
            excerpt: "Discussing source evidence, local indexing, and search quality.",
            text: "[user · example-event-1]\nCan we search our project memories across tools?\n\n[assistant · example-event-2]\nStart by preserving the original sources and measuring retrieval quality.")]
        library.sessionCount = 1
        library.conversationSources = [
            PersonalConversationSource(id: "claude", name: "Claude", count: 1, metadataOnlyCount: 0, enabled: true),
            PersonalConversationSource(id: "cursor", name: "Cursor / Cursor CLI", count: 3, metadataOnlyCount: 1, enabled: true)
        ]
        var checkCount = 0
        func require(_ valid: Bool, _ message: String) throws {
            checkCount += 1
            if !valid { throw PersonalMemoryIndexChecksFailure(message: message) }
        }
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

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        var readerScopes: Set<PersonalSearchLibrary.Scope> = []
        let host = NSHostingView(rootView: PersonalSearchView(library: library, conversationDetail: { _ in
            readerScopes.insert(library.scope)
            return AnyView(Text("Example full conversation reader").frame(maxWidth: .infinity, maxHeight: .infinity))
        }).frame(width: 1280, height: 800))
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        for (name, scope, presentation, appearance) in [
            ("results-light", PersonalSearchLibrary.Scope.all, PersonalSearchLibrary.Presentation.results, NSAppearance.Name.aqua),
            ("map-dark", .all, .map, .darkAqua),
            ("timeline-light", .all, .timeline, .aqua),
            ("conversations-light", .conversations, .results, .aqua),
            ("conversations-dark", .conversations, .results, .darkAqua),
            ("everything-conversation-dark", .all, .results, .darkAqua)
        ] {
            library.selectScope(scope)
            library.query = ""
            library.sourceFilter = "All sources"
            library.selectedID = (scope == .conversations || name == "everything-conversation-dark") ? conversation.id : library.memories.first?.id
            library.presentation = presentation
            host.appearance = NSAppearance(named: appearance)
            try await Task.sleep(nanoseconds: 350_000_000)
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                throw PersonalMemoryIndexChecksFailure(message: "Could not allocate native render")
            }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else {
                throw PersonalMemoryIndexChecksFailure(message: "Could not encode native render")
            }
            try png.write(to: output.appendingPathComponent("\(name).png"))
        }
        try require(readerScopes.contains(.all) && readerScopes.contains(.conversations),
                    "The same full conversation reader must render under Everything and the Conversations filter")
        library.query = ""
        library.sourceFilter = "All sources"
        let quickView = RaphaelQuickSearchView(library: library, onOpen: { _ in }, onOpenLibrary: {}, onSources: {}, onDismiss: {})
            .environment(\.colorScheme, .dark).background(Surface.chrome).fixedSize()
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
            .environment(\.colorScheme, .dark).background(Surface.chrome).fixedSize())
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
        print("Personal Search: \(checkCount) view-model behavior checks passed; 9 native view renders written to \(output.path)")
    }

    struct PersonalMemoryIndexChecksFailure: Error { let message: String }
}
