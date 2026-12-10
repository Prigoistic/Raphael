import SwiftUI
import AppKit
@testable import AgentSessions

/// Renders the real conversation reader (`TranscriptBlockListView`) against a
/// fictional session and checks its layout. No user transcripts are read.
@main
struct TranscriptReaderRenderCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            do { try await checkAndRender(); exit(0) }
            catch { fputs("Transcript reader render failed: \(error)\n", stderr); exit(1) }
        }
        app.run()
    }

    struct Failure: Error, CustomStringConvertible { let description: String }

    static let start = Date(timeIntervalSince1970: 1_793_664_000)

    static func event(_ n: Int, _ kind: SessionEventKind, text: String? = nil,
                      tool: String? = nil, input: String? = nil, output: String? = nil) -> SessionEvent {
        SessionEvent(id: "fixture-\(n)", timestamp: start.addingTimeInterval(Double(n) * 7), kind: kind,
                     role: kind == .user ? "user" : kind == .assistant ? "assistant" : nil,
                     text: text, toolName: tool, toolInput: input, toolOutput: output,
                     messageID: "message-\(n)", parentID: nil, isDelta: false, rawJSON: "{}")
    }

    static var fixture: Session {
        let events = [
            event(1, .user, text: "Can you check why the tide-table importer skips the first row?"),
            event(2, .assistant, text: "I'll look at the parser first. The importer reads `tides.csv` and maps each row to a `TideReading`."),
            event(3, .tool_call, tool: "Bash", input: #"{"command":"sed -n 1,40p Sources/Importer/TideParser.swift"}"#),
            event(4, .tool_result, tool: "Bash", output: (1...26).map { "\($0)\tlet column\($0) = row[\($0)]" }.joined(separator: "\n")),
            event(5, .assistant, text: """
            ## What is happening

            The parser treats the first line as a header **unconditionally**, so files exported without a header lose their first reading. A fixed-width tide file from the harbour office has no header, which is why only those imports are affected.

            The safest fix is to detect the header by content rather than by position:

            ```swift
            let hasHeader = firstRow.allSatisfy { Double($0) == nil }
            let rows = hasHeader ? lines.dropFirst() : lines[...]
            ```

            - Files with a header keep working.
            - Files without one now import every row.
            """),
            event(6, .error, text: "error: TideParserTests.testHeaderlessImport failed: expected 24 readings, found 23"),
            event(7, .user, text: "Looks right. Apply it and rerun the tests."),
            event(8, .tool_call, tool: "Edit", input: #"{"file_path":"Sources/Importer/TideParser.swift"}"#),
            event(9, .tool_result, tool: "Edit", output: "Applied 1 edit."),
            event(10, .tool_call, tool: "Bash", input: #"{"command":"swift test --filter TideParserTests"}"#),
            event(11, .tool_result, tool: "Bash", output: "Test Suite 'TideParserTests' passed.\nExecuted 6 tests, with 0 failures"),
            event(12, .assistant, text: "Done. All six parser tests pass, including the headerless import.")
        ]
        return Session(id: "fixture-reader-session", source: .claude, startTime: start,
                       endTime: start.addingTimeInterval(120), model: "example-model",
                       filePath: "/example/fixture.jsonl", eventCount: events.count, events: events)
    }

    struct Harness: View {
        let state: TranscriptDerivedState
        let session: Session
        var body: some View {
            TranscriptBlockListView(derivedState: state, session: session, fontSize: 13,
                                    findMatchCount: .constant(0), findCurrentIndex: .constant(0),
                                    unifiedMatchCount: .constant(0), unifiedCurrentIndex: .constant(0))
                .background(Surface.paper)
        }
    }

    @MainActor
    static func checkAndRender() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/transcript-reader-preview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let fonts = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../AgentSessions/Resources/Fonts")
        let missingFaces = RaphaelType.register(fontsIn: fonts)
        guard missingFaces.isEmpty else { throw Failure(description: "Alegreya faces missing: \(missingFaces)") }
        var checks = 0
        func require(_ ok: Bool, _ message: String) throws {
            checks += 1
            if !ok { throw Failure(description: message) }
        }

        let session = fixture
        let state = TranscriptDerivedState()
        state.update(session: session, settings: .init(skipAgentsPreamble: false, reviewCardsEnabled: false))
        let deadline = Date().addingTimeInterval(10)
        while state.isComputing && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        try require(!state.snapshot.blocks.isEmpty, "The fixture session must produce transcript blocks")

        for (name, width, appearance) in [("reader-light", 980.0, NSAppearance.Name.aqua),
                                          ("reader-dark", 980.0, .darkAqua),
                                          ("reader-narrow-dark", 520.0, .darkAqua)] {
            let size = NSSize(width: width, height: 1500)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            let host = NSHostingView(rootView: Harness(state: state, session: session))
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            try await settle(host)

            let table = try find(BlockTableView.self, in: host)
            let controller = try unwrap(table.selectionOwner, "The table must be wired to its controller")
            if let group = controller.rows.first(where: { $0.isToolCard && $0.toolBlocks.count == 2 }) {
                let collapsed = table.rect(ofRow: controller.rows.firstIndex(of: group)!).height
                try require(collapsed == TranscriptReaderStyle.eventHeight + 2 * TranscriptReaderStyle.eventSpacing,
                            "A collapsed tool row must be one quiet line, got \(collapsed)pt")
                controller.toggleToolExpansion(rowID: group.id)
                try await settle(host)
                let expanded = table.rect(ofRow: controller.rows.firstIndex(of: group)!).height
                try require(expanded > collapsed + 100, "Expanding a tool row must reveal its output")
            } else {
                try require(false, "The fixture must yield a call/output tool row")
            }

            let column = TranscriptReaderStyle.column(width: table.bounds.width)
            for index in 0..<table.numberOfRows {
                guard let cell = table.view(atColumn: 0, row: index, makeIfNecessary: true) as? BlockCardCellView else { continue }
                cell.layoutSubtreeIfNeeded()
                let row = controller.rows[index]
                let body = cell.bodyText.frame
                guard !cell.bodyText.isHidden else { continue }
                try require(body.maxY <= cell.bounds.height + 0.5,
                            "Row \(index) body overflows its measured height (\(body.maxY) > \(cell.bounds.height); cell width \(cell.bounds.width), table width \(table.bounds.width))")
                let manager = try unwrap(cell.bodyText.layoutManager, "Body text has a layout manager")
                let used = manager.usedRect(for: cell.bodyText.textContainer!)
                try require(abs(used.height - body.height) <= 1, "Row \(index) body frame must fit its text")
                try require(body.width <= TranscriptReaderStyle.measure + 0.5, "Text must keep a readable measure")
                switch row.primaryBlock.kind {
                case .user where !row.isToolCard:
                    try require(abs(body.maxX + TranscriptReaderStyle.surfacePadding.width - (column.x + column.width)) < 1,
                                "User bubbles align to the trailing edge")
                    try require(body.minX > column.x + 40, "A short user bubble shrinks to its text")
                case .assistant where !row.isToolCard:
                    try require(abs(body.minX - column.x) < 1, "Assistant prose aligns to the leading edge of the column")
                default:
                    break
                }
            }

            host.layoutSubtreeIfNeeded()
            let bitmap = try unwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "Could not allocate render")
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let paper = try unwrap(bitmap.colorAt(x: 4, y: 4)?.usingColorSpace(.sRGB), "Could not sample paper")
            try require(appearance == .aqua ? paper.brightnessComponent > 0.9 : paper.brightnessComponent < 0.25,
                        "\(name) must render its own appearance (paper brightness \(paper.brightnessComponent))")
            let png = try unwrap(bitmap.representation(using: .png, properties: [:]), "Could not encode render")
            try png.write(to: output.appendingPathComponent("\(name).png"))
            window.close()
        }
        print("Transcript reader render checks passed: \(checks) (\(output.path))")
    }

    @MainActor
    static func settle(_ host: NSView) async throws {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 150_000_000)
        }
    }

    static func unwrap<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw Failure(description: message) }
        return value
    }

    @MainActor
    static func find<T: NSView>(_ type: T.Type, in view: NSView) throws -> T {
        if let match = view as? T { return match }
        for child in view.subviews { if let match = try? find(type, in: child) { return match } }
        throw Failure(description: "No \(T.self) in the rendered reader")
    }
}
