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
        func require(_ valid: Bool, _ message: String) throws {
            if !valid { throw PersonalMemoryIndexChecksFailure(message: message) }
        }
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

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: PersonalSearchView(library: library).frame(width: 1280, height: 800))
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        for (name, presentation, appearance) in [
            ("results-light", PersonalSearchLibrary.Presentation.results, NSAppearance.Name.aqua),
            ("map-dark", .map, .darkAqua),
            ("timeline-light", .timeline, .aqua)
        ] {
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
        // Exercise the real asynchronous memory search after render tasks have settled.
        library.query = "\"semantic retrieval\""
        await library.searchMemory()
        try require(library.memories.count == 1 && library.memories[0].title == "Evaluation first", "Search state must publish the matching original passage")
        print("Personal Search: 9 view-model behavior checks passed; 3 native view renders written to \(output.path)")
    }

    struct PersonalMemoryIndexChecksFailure: Error { let message: String }
}
