import XCTest
@testable import AgentSessions

final class PersonalMemoryIndexTests: XCTestCase {
    func testIndexFindsCitedInstructionAndDoesNotRewriteSource() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("CLAUDE.md")
        let original = "# Commands\nUse pnpm.\n"
        try original.write(to: file, atomically: true, encoding: .utf8)
        let index = try PersonalMemoryIndex(url: root.appendingPathComponent("index.sqlite"))
        _ = try await index.refresh(roots: [PersonalSearchRoot(path: root.path, name: "Test", mode: .agentFiles)])
        let records = try await index.search("pnpm")
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.kind, .instruction)
        XCTAssertEqual(records.first?.line, 1)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), original)
    }

    func testChunkCitationsReconstructTheOriginalDocument() {
        let text = (1...200).map { "Source line \($0)" }.joined(separator: "\n")
        let passages = PersonalMemoryIndex.passages(text, filename: "MEMORY.md")
        XCTAssertEqual(passages.map(\.body).joined(separator: "\n"), text)
        XCTAssertEqual(passages.last?.last, 200)
        XCTAssertTrue(passages.allSatisfy { $0.last - $0.first < 80 })
    }

    func testExplicitNotesAndAgentRulesHaveDistinctScope() {
        let rules = PersonalSearchRoot(path: "/fixture", name: "Project", mode: .agentFiles)
        let notes = PersonalSearchRoot(path: "/fixture", name: "Notes", mode: .notes)
        let readme = URL(fileURLWithPath: "/fixture/README.md")
        XCTAssertFalse(PersonalMemoryIndex.accepts(readme, root: rules))
        XCTAssertTrue(PersonalMemoryIndex.accepts(readme, root: notes))
        XCTAssertTrue(PersonalMemoryIndex.accepts(URL(fileURLWithPath: "/fixture/.cursor/rules/style.mdc"), root: rules))
        XCTAssertEqual(PersonalMemoryIndex.kind(at: URL(fileURLWithPath: "/fixture/.claude/rules/tests.md")), .instruction)
    }
}
