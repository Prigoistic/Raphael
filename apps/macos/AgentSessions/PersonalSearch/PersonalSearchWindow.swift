import SwiftUI
import Combine

/// Adapts the existing provider/search pipeline. No second transcript parser or
/// competing session database is introduced by the personal-search window.
struct PersonalSearchWindow: View {
    @ObservedObject var unified: UnifiedSessionIndexer
    @StateObject private var library = PersonalSearchLibrary()
    @StateObject private var coordinator: SearchCoordinator
    private let store: SearchSessionStore

    init(unified: UnifiedSessionIndexer, catalog: SessionProviderCatalog) {
        self.unified = unified
        let adapters = Dictionary(uniqueKeysWithValues: SessionSourceRegistry.ordered.map {
            ($0.descriptor.source, catalog[$0.descriptor.source].searchAdapter)
        })
        let store = SearchSessionStore(adapters: adapters)
        self.store = store
        _coordinator = StateObject(wrappedValue: SearchCoordinator(store: store))
    }

    var body: some View {
        PersonalSearchView(library: library,
            searchConversations: search,
            resolveConversation: preview,
            openConversation: open)
        .onReceive(coordinator.$results) { sessions in
            guard !library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            library.conversations = sessions.prefix(100).map(Self.record)
            library.reconcileSelection()
        }
        .onReceive(coordinator.$isRunning) { library.isSearchingConversations = $0 }
        .onReceive(unified.$allSessions) { sessions in
            let allowed = unified.allowedSearchSources()
            library.sessionCount = sessions.filter { allowed.contains($0.source) }.count
            // An active search is restarted on the authoritative dataset revision
            // below. For the empty query, keep the recent list fresh directly.
            if library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showRecent(sessions) }
        }
        .onReceive(unified.$searchDatasetMembershipRevision.dropFirst().debounce(for: .milliseconds(100), scheduler: RunLoop.main)) { _ in
            if !library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { search(library.query) }
        }
        .onDisappear { coordinator.cancel() }
    }

    private func showRecent(_ sessions: [Session]) {
        let allowed = unified.allowedSearchSources()
        library.conversations = sessions.filter { allowed.contains($0.source) && !$0.isHousekeeping }
            .sorted { $0.modifiedAt > $1.modifiedAt }.prefix(100).map(Self.record)
        library.reconcileSelection()
    }

    private func search(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            coordinator.cancel()
            showRecent(unified.allSessions)
            return
        }
        coordinator.start(query: trimmed, filters: Filters(query: trimmed),
            allowed: unified.allowedSearchSources(), enableDeepScan: false, all: unified.allSessions)
    }

    private static func record(_ session: Session) -> PersonalSearchRecord {
        PersonalSearchRecord(id: "session:\(session.source.rawValue):\(session.id)", kind: .conversation,
            title: session.listTitle, source: session.source.rawValue.capitalized, path: session.filePath,
            line: nil, endLine: nil, modified: session.modifiedAt,
            excerpt: session.rowRepoDisplay,
            text: "Select this conversation to read matching user and assistant messages. Full tool activity is available in Open transcript.")
    }

    private func session(for record: PersonalSearchRecord) -> Session? {
        unified.allSessions.first { record.id == "session:\($0.source.rawValue):\($0.id)" }
    }

    private func preview(_ record: PersonalSearchRecord, query: String) async throws -> PersonalSearchRecord {
        guard let session = session(for: record) else {
            throw PersonalIndexError.unsafeFile("This conversation is no longer in the current archive. Refresh and try again.")
        }
        let store = self.store
        let parsed = await Task.detached(priority: .utility) { await store.parseFull(session: session) }.value
        try Task.checkCancellation()
        guard let parsed else {
            throw PersonalIndexError.unsafeFile("Could not read this conversation. Use Open transcript for the provider's detailed status.")
        }
        let tokens = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let messages = parsed.events.filter { ($0.kind == .user || $0.kind == .assistant) && !($0.text ?? "").isEmpty }
        let matching = tokens.isEmpty ? messages : messages.filter { event in
            let lower = (event.text ?? "").lowercased()
            return tokens.contains { lower.contains($0) }
        }
        // A title/tool-only hit must not be misrepresented as matching dialogue.
        let selected = Array((matching.isEmpty ? messages : matching).prefix(12))
        var result = record
        result.eventID = selected.first?.id
        var remaining = 24_000
        var blocks: [String] = []
        if matching.isEmpty && !tokens.isEmpty {
            blocks.append("No matching dialogue excerpt. This result may match its title, metadata, or tool activity. Showing opening messages; use Open transcript for the full source.")
        }
        for event in selected {
            guard remaining > 0 else { break }
            let original = event.text ?? ""
            let text = String(original.prefix(remaining))
            remaining -= text.count
            blocks.append("[\(event.kind.rawValue) · event \(event.id)]\n\(text)" + (text.count < original.count ? "\n[excerpt truncated]" : ""))
        }
        if selected.count < (matching.isEmpty ? messages.count : matching.count) || remaining == 0 {
            blocks.append("[Preview limited to 12 messages / 24,000 characters. Open transcript for the complete conversation.]")
        }
        result.text = blocks.isEmpty ? "No user or assistant text is available in this source." : blocks.joined(separator: "\n\n")
        result.excerpt = String((selected.first?.text ?? result.excerpt).prefix(240))
        return result
    }

    private func open(_ record: PersonalSearchRecord) {
        guard let session = session(for: record) else { return }
        // The existing pending-navigation bridge also handles a closed main
        // window and reveals a session hidden by that window's filters.
        CockpitNavigationBridge.store(PendingCockpitNavigationRequest(
            unifiedSessionID: session.id, sourceRawValue: session.source.rawValue,
            runtimeSessionID: nil, logPath: session.filePath,
            workingDirectory: session.cwd, createdAt: Date()))
        AppWindowRouter.showAgentSessionsWindow()
        NotificationCenter.default.post(name: .navigateToSessionFromCockpit, object: session.id,
            userInfo: ["source": session.source.rawValue, "logPath": session.filePath,
                       "workingDirectory": session.cwd ?? ""])
    }
}

struct OpenPersonalSearchWindowButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Search Raphael…") { openWindow(id: "PersonalSearch") }
            .keyboardShortcut("k", modifiers: [.command, .shift])
    }
}
