import Combine
import Foundation

/// Isolated retrieval composition. It never changes the workspace/notch query.
@MainActor
final class LocalAPIRetrieval {
    private let unified: UnifiedSessionIndexer
    private let store: SearchSessionStore
    init(unified: UnifiedSessionIndexer, catalog: SessionProviderCatalog) {
        self.unified = unified
        store = SearchSessionStore(
            adapters: Dictionary(
                uniqueKeysWithValues: SessionSourceRegistry.ordered.map {
                    ($0.descriptor.source, catalog[$0.descriptor.source].searchAdapter)
                }))
    }
    var source: LocalAPIDataSource {
        LocalAPIDataSource(
            search: { [weak self] q, grants in
                guard let self else { throw LocalAPIError.message("Archive unavailable.") }
                return try await self.search(q, grants: grants)
            },
            validate: { [weak self] passage, grant in
                await self?.validate(passage, grant: grant) ?? false
            })
    }
    private func candidate(_ session: Session, grant: LocalAPIGrant) -> Bool {
        grant.matchesConversation(provider: session.source.rawValue,
            project: session.rowProjectIdentity?.canonicalRootPath, transcript: session.filePath)
            && unified.allowedSearchSources().contains(session.source)
            && !session.isSubagent
            && !session.isHousekeeping
            && !PersonalSearchWindow.isMetadataOnly(session) && LocalAPIExportPolicy.safePath(session.filePath)
    }
    private func search(_ text: String, grants: [LocalAPIGrant]) async throws -> [LocalAPIPassage] {
        let query = try LocalAPIQuery(text)
        var output: [LocalAPIPassage] = []
        for grant in grants where grant.kind != .conversations {
            try Task.checkCancellation()
            guard LocalAPIExportPolicy.acceptableRoot(grant.path) else { continue }
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(
                "Raphael-share-" + UUID().uuidString)
            try FileManager.default.createDirectory(
                at: scratch, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: scratch) }
            let index = try PersonalMemoryIndex(url: scratch.appendingPathComponent("index.sqlite"))
            _ = try await index.refresh(
                roots: [grant.root],
                exportFilter: { url, content in
                    guard LocalAPIExportPolicy.safePath(url.path), LocalAPIExportPolicy.safeText(content),
                        LocalAPIExportPolicy.contained(url.path, in: grant.path),
                        url.resolvingSymlinksInPath().path == url.path
                    else { return false }
                    return grant.kind.accepts(PersonalMemoryIndex.kind(at: url))
                })
            let records = try await index.search(query.text, limit: 200 - output.count)
            let originals = await Task.detached(priority: .utility) {
                var files: [String: (String, String)] = [:]
                for path in Set(records.map(\.path)) {
                    files[path] = LocalAPIExportPolicy.readFile(path, root: grant.path)
                }
                return files
            }.value
            for record in records {
                guard let (content, revision) = originals[record.path], let line = record.line,
                    let last = record.endLine,
                    PersonalMemoryIndex.passages(content, filename: URL(fileURLWithPath: record.path).lastPathComponent)
                        .contains(where: { $0.first == line && $0.last == last && $0.body == record.text }),
                    LocalAPIExportPolicy.safeRecord(record)
                else { continue }
                output.append(.init(record: record, grantID: grant.id, kind: grant.kind, revision: revision))
            }
            if output.count >= 200 { return Array(output.prefix(200)) }
        }
        let conversationGrants = grants.filter { $0.kind == .conversations }
        guard !conversationGrants.isEmpty else { return output }
        let candidates = unified.allSessions.filter { session in
            conversationGrants.contains(where: { candidate(session, grant: $0) })
        }
        guard !candidates.isEmpty else { return output }
        // No shared FTS database: every candidate reaching this coordinator has
        // already passed project/provider scope. Verify hits in dialogue below.
        let coordinator = SearchCoordinator(store: store, db: nil)
        let completion = LocalAPISearchCompletion()
        completion.observer = coordinator.$isRunning.receive(on: DispatchQueue.main).sink { running in
            if running { completion.started = true } else if completion.started { completion.finished = true }
        }
        defer {
            coordinator.cancel()
            completion.observer?.cancel()
        }
        coordinator.start(
            query: query.text, filters: Filters(query: query.text), allowed: Set(candidates.map(\.source)),
            enableDeepScan: false, all: candidates)
        for _ in 0..<600 {
            try Task.checkCancellation()
            if completion.finished { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        guard completion.finished else { throw LocalAPIError.message("Search timed out.") }
        for session in coordinator.results {
            try Task.checkCancellation()
            guard let grant = conversationGrants.first(where: { candidate(session, grant: $0) }),
                let before = LocalAPIExportPolicy.revision(URL(fileURLWithPath: session.filePath)),
                let parsed = await Task.detached(
                    priority: .utility, operation: { [store] in await store.parseFull(session: session) }
                ).value,
                candidate(parsed, grant: grant),
                before == LocalAPIExportPolicy.revision(URL(fileURLWithPath: session.filePath))
            else { continue }
            let messages = parsed.events.filter { event in
                LocalAPIExportPolicy.dialogueAllowed(
                    kind: event.kind.rawValue, role: event.role, rawJSON: event.rawJSON) && !(event.text ?? "").isEmpty
            }
            // Reject the entire dialogue if any user/assistant content is unsafe;
            // do not truncate first and accidentally hide an exclusion marker.
            guard messages.allSatisfy({ LocalAPIExportPolicy.safeText($0.text ?? "") }) else { continue }
            let dialogue = messages.map { $0.text ?? "" }.joined(separator: "\n")
            guard query.matches(dialogue) else { continue }  // tool/system/title-only hits reveal nothing
            let matching = messages.filter { query.matches($0.text ?? "") }
            let chosen = matching.isEmpty ? messages : matching
            var blocks: [String] = []
            var remaining = 23_000
            for event in chosen.prefix(12) where remaining > 0 {
                let prefix = "[\(event.kind.rawValue) · event \(event.id)]\n"
                let text = String((event.text ?? "").prefix(max(0, remaining - prefix.count)))
                let block = prefix + text
                blocks.append(block)
                remaining -= block.count
            }
            guard !blocks.isEmpty else { continue }
            var record = PersonalSearchWindow.record(session)
            record.text =
                blocks.joined(separator: "\n\n")
                + "\n\n[Bounded dialogue excerpt: at most 12 messages / 24,000 characters. System, tool, and internal events are not exported.]"
            record.eventID = chosen.first?.id
            record.excerpt = String((chosen.first?.text ?? "").prefix(240))
            guard LocalAPIExportPolicy.safeRecord(record) else { continue }
            output.append(.init(record: record, grantID: grant.id, kind: .conversations, revision: before))
            if output.count >= 200 { break }
        }
        return Array(output.prefix(200))
    }
    private func validate(_ passage: LocalAPIPassage, grant: LocalAPIGrant) async -> Bool {
        guard passage.grantID == grant.id, passage.kind == grant.kind, LocalAPIExportPolicy.safeRecord(passage.record),
            LocalAPIExportPolicy.acceptableRoot(grant.path)
        else { return false }
        if grant.kind == .conversations {
            return unified.allSessions.contains {
                candidate($0, grant: grant) && passage.record.id == "session:\($0.source.rawValue):\($0.id)"
                    && passage.revision == LocalAPIExportPolicy.revision(URL(fileURLWithPath: $0.filePath))
            }
        }
        return await Task.detached(priority: .utility) {
            guard let (_, revision) = LocalAPIExportPolicy.readFile(passage.record.path, root: grant.path) else {
                return false
            }
            return revision == passage.revision
        }.value
    }
}

@MainActor private final class LocalAPISearchCompletion {
    var started = false
    var finished = false
    var observer: AnyCancellable?
}
