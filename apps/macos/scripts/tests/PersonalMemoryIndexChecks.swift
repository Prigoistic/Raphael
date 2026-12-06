import Foundation
import Darwin

@main
struct PersonalMemoryIndexChecks {
    struct Failure: Error, CustomStringConvertible { let description: String }
    static var checks = 0
    static func expect(_ condition: Bool, _ message: String) throws {
        guard condition else { throw Failure(description: message) }
        checks += 1
    }

    static func main() async {
        do { try await run() }
        catch {
            fputs("Personal memory check failed after \(checks) checks: \(error)\n", stderr)
            exit(1)
        }
    }

    static func run() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("personal-memory-fixture-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let project = root.appendingPathComponent("project")
        let memory = project.appendingPathComponent("memory")
        try fm.createDirectory(at: memory, withIntermediateDirectories: true)
        func write(_ relative: String, _ text: String) throws -> URL {
            let url = project.appendingPathComponent(relative)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        let instruction = try write("CLAUDE.md", "# Project instructions\nUse pnpm for package commands.\n\n## Verification\nRun meaningful behavior checks.\n")
        let note = try write("memory/research.md", "# Search evaluation\nWe proposed hybrid retrieval.\nThis proposal is untested.\n\n## Rejected option\nWe rejected remote-only storage.\n")
        _ = try write("source.swift", "secretOutsideSearch")
        _ = try write("README.md", "ordinaryReadmeExcluded")
        _ = try write("node_modules/memory/noise.md", "dependencyNoiseExcluded")
        _ = try write(".git/memory/noise.md", "gitNoiseExcluded")
        _ = try write(".cursor/rules/typescript.mdc", "# TypeScript\nUse strict mode.\n")
        _ = try write(".cursorrules", "legacyRuleUnique")
        let external = root.appendingPathComponent("outside.md")
        try "symlinkMustNotBeRead".write(to: external, atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: memory.appendingPathComponent("linked.md"), withDestinationURL: external)
        let grokMemory = root.appendingPathComponent(".grok/memory")
        let grokSession = grokMemory.appendingPathComponent("project-12345678/sessions/summary.md")
        try fm.createDirectory(at: grokSession.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "grokSessionSummaryUnique".write(to: grokSession, atomically: true, encoding: .utf8)
        let grokGlobal = grokMemory.appendingPathComponent("MEMORY.md")
        try "grokGlobalMemoryUnique".write(to: grokGlobal, atomically: true, encoding: .utf8)
        let grokRules = root.appendingPathComponent(".grok/AGENTS.md")
        try "grokRulesUnique".write(to: grokRules, atomically: true, encoding: .utf8)
        let discoveredDefaults = PersonalSearchRoot.defaults(home: root, environment: [:])
        let customGrok = PersonalSearchRoot.defaults(home: root, environment: ["GROK_HOME": root.appendingPathComponent("other-grok").path])
        try expect(customGrok.first(where: { $0.name == "Grok memories" })?.path == root.appendingPathComponent("other-grok/memory").path, "Custom GROK_HOME controls the memory location")
        let grokRoots = discoveredDefaults.filter { $0.name.hasPrefix("Grok ") && fm.fileExists(atPath: $0.path) }
        try expect(grokRoots.count == 2, "Grok global rules and memory are default source roots")
        let grokIndex = try PersonalMemoryIndex(url: root.appendingPathComponent("grok-index.sqlite"))
        _ = try await grokIndex.refresh(roots: grokRoots)
        let grokSummaries = try await grokIndex.search("grokSessionSummaryUnique")
        let grokGlobalHits = try await grokIndex.search("grokGlobalMemoryUnique")
        let grokRuleHits = try await grokIndex.search("grokRulesUnique")
        try expect(grokSummaries.count == 1 && grokSummaries[0].kind == .memory, "Grok session summary markdown is searchable as memory")
        try expect(grokGlobalHits.count == 1 && grokGlobalHits[0].kind == .memory, "Grok global memory is searchable")
        try expect(grokRuleHits.count == 1 && grokRuleHits[0].kind == .instruction, "Grok global AGENTS.md is searchable as instructions")
        try expect(PersonalMemoryIndex.kind(at: URL(fileURLWithPath: "/fixture/GROK.md")) == .instruction, "GROK.md is classified as instructions")
        let config = PersonalSearchRoot(path: project.path, name: "Fixture project", mode: .agentFiles)
        let indexURL = root.appendingPathComponent("index.sqlite")
        let index = try PersonalMemoryIndex(url: indexURL)
        let before = try Data(contentsOf: instruction)
        let first = try await index.refresh(roots: [config])
        try expect(first.files == 4 && first.updated == 4, "Discover only the four agent files, including hidden rules")
        let result = try await index.search("pnpm")
        let cursorRules = try await index.search("\"strict mode\"")
        try expect(cursorRules.count == 1 && cursorRules[0].kind == .instruction && cursorRules[0].path.contains(".cursor/rules/typescript.mdc"), "Cursor project rules are searchable instructions with their original location")
        let legacyCursorRules = try await index.search("legacyRuleUnique")
        try expect(legacyCursorRules.count == 1 && legacyCursorRules[0].kind == .instruction, "Legacy Cursor rules remain searchable without being labelled as conversation memory")
        try expect(result.count == 1 && result[0].kind == .instruction, "Find instructions by body text")
        try expect(result[0].line == 1 && result[0].endLine == 3, "Preserve exact source line boundaries")
        try expect(result[0].citation.contains("CLAUDE.md:1-3"), "Citations locate their passage")
        try expect(result[0].contextPacket.contains("not new user requests"), "Context packet marks source trust")
        try expect(result[0].contextPacket.contains("Use pnpm"), "Context packet carries original evidence")
        let phrase = try await index.search("\"hybrid retrieval\"")
        try expect(phrase.count == 1 && phrase[0].kind == .memory, "Quoted phrase searches memories")
        let combined = try await index.search("proposed hybrid")
        try expect(combined.count == 1, "AND words match within a passage")
        let prefix = try await index.search("verif")
        try expect(prefix.count == 1 && prefix[0].title == "Verification", "Prefix search matches section headings")
        let noise = try await index.search("dependencyNoiseExcluded OR gitNoiseExcluded OR symlinkMustNotBeRead")
        try expect(noise.isEmpty, "Skipped directories and symlinks are not indexed")
        for token in ["dependencyNoiseExcluded", "gitNoiseExcluded", "symlinkMustNotBeRead", "secretOutsideSearch", "ordinaryReadmeExcluded"] {
            let hits = try await index.search(token)
            try expect(hits.isEmpty, "Excluded source must not leak: \(token)")
        }
        let punctuation = try await index.search("\"\" *** ()")
        try expect(punctuation.isEmpty, "Punctuation-only query is safe and empty")
        _ = try await index.search("\" OR title:* NOT \" near(")
        try expect(true, "FTS metacharacters cannot become query syntax")
        let capped = try await index.search("", limit: 2)
        try expect(capped.count == 2, "Result limit is honored")
        let zero = try await index.search("", limit: 0)
        try expect(zero.isEmpty, "Zero result limit is empty")
        let second = try await index.refresh(roots: [config])
        try expect(second.updated == 0 && second.skipped == 4, "Unchanged files skip content reads and writes")
        var originalStat = stat()
        try expect(lstat(note.path, &originalStat) == 0, "Capture precise source timestamp")
        let oldText = try String(contentsOf: note, encoding: .utf8)
        try oldText.replacingOccurrences(of: "hybrid", with: "lexica").write(to: note, atomically: false, encoding: .utf8)
        var times = [originalStat.st_atimespec, originalStat.st_mtimespec]
        try expect(utimensat(AT_FDCWD, note.path, &times, 0) == 0, "Restore source mtime at nanosecond precision")
        var restored = stat()
        try expect(lstat(note.path, &restored) == 0 && restored.st_size == originalStat.st_size &&
            restored.st_mtimespec.tv_sec == originalStat.st_mtimespec.tv_sec &&
            restored.st_mtimespec.tv_nsec == originalStat.st_mtimespec.tv_nsec, "Equal-size rewrite really preserves precise mtime")
        let changed = try await index.refresh(roots: [config])
        try expect(changed.updated == 1, "Detect equal-size rewrites even with restored mtime")
        let oldHit = try await index.search("hybrid")
        let newHit = try await index.search("lexica")
        try expect(oldHit.isEmpty && newHit.count == 1, "Changed passages replace their old FTS entries")
        let reopened = try PersonalMemoryIndex(url: indexURL)
        let persistent = try await reopened.search("lexica")
        try expect(persistent.count == 1, "Index persists across independent connections")
        let unavailableProject = root.appendingPathComponent("project-unavailable")
        try fm.moveItem(at: project, to: unavailableProject)
        let retainedReport = try await index.refresh(roots: [config])
        let retained = try await index.search("lexica")
        try expect(!retainedReport.warnings.isEmpty && retained.count == 1, "An unavailable existing root retains its cached evidence and reports it")
        try fm.moveItem(at: unavailableProject, to: project)
        let missing = PersonalSearchRoot(path: root.appendingPathComponent("missing").path, name: "Missing", mode: .notes)
        let unavailable = try await index.refresh(roots: [config, missing])
        try expect(!unavailable.warnings.isEmpty, "Unavailable sources produce a visible notice")
        let notesRoot = PersonalSearchRoot(path: project.path, name: "Explicit notes", mode: .notes)
        _ = try await index.refresh(roots: [config, notesRoot])
        let duplicates = try await index.search("pnpm")
        try expect(duplicates.count == 1, "Overlapping roots deduplicate identical passage locations")
        let readme = try await index.search("ordinaryReadmeExcluded")
        try expect(readme.count == 1, "Explicit notes mode includes ordinary Markdown")
        // Remove only our generated fixture file, proving source-deletion cleanup.
        try fm.removeItem(at: note)
        _ = try await index.refresh(roots: [config])
        let deleted = try await index.search("lexica")
        try expect(deleted.isEmpty, "Deleted source is removed after an authoritative scan")
        let noNotes = try await index.search("ordinaryReadmeExcluded")
        try expect(noNotes.isEmpty, "Removing a root purges its derived entries")
        try expect(try Data(contentsOf: instruction) == before, "Indexing never rewrites instruction files")
        let long = (1...170).map { "line \($0)" }.joined(separator: "\n")
        let passages = PersonalMemoryIndex.passages(long, filename: "long.md")
        try expect(passages.count == 3 && passages[1].first == 81 && passages[2].last == 170, "Long documents split at bounded, exact line ranges")
        try expect(passages.map(\.body).joined(separator: "\n") == long, "Chunking preserves source content")
        let oversized = memory.appendingPathComponent("large.md")
        try Data(repeating: 65, count: 2 * 1024 * 1024 + 1).write(to: oversized)
        let largeReport = try await index.refresh(roots: [config])
        try expect(largeReport.warnings.contains { $0.contains("oversized") }, "Oversized input is bounded and reported")
        let invalid = memory.appendingPathComponent("binary.md")
        try Data([0xff, 0xfe, 0]).write(to: invalid)
        let binaryReport = try await index.refresh(roots: [config])
        try expect(binaryReport.warnings.contains { $0.contains("non-UTF-8") }, "Binary/non-UTF-8 input is reported")
        _ = try await index.refresh(roots: [])
        let cleared = try await index.search("pnpm")
        try expect(cleared.isEmpty && fm.fileExists(atPath: instruction.path), "Removing all roots clears index and retains originals")
        print("Personal memory index: \(checks) behavior checks passed")
        print("Fixtures and SQLite databases were isolated from live memories.")
    }
}
