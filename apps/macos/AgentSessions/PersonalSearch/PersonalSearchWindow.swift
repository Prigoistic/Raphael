import SwiftUI
import AppKit
import Combine

/// Adapts the existing provider/search pipeline. No second transcript parser or
/// competing session database is introduced by the personal-search window.
struct PersonalSearchWindow: View {
    @ObservedObject var unified: UnifiedSessionIndexer
    @StateObject private var library = PersonalSearchLibrary()
    @StateObject private var coordinator: SearchCoordinator
    private let store: SearchSessionStore
    private let catalog: SessionProviderCatalog
    @StateObject private var transcriptFocus = WindowFocusCoordinator()
    @StateObject private var transcriptSearch = UnifiedSearchState()
    @Environment(CodexActiveSessionsModel.self) private var activeSessions

    init(unified: UnifiedSessionIndexer, catalog: SessionProviderCatalog, library: PersonalSearchLibrary? = nil) {
        self.unified = unified
        self.catalog = catalog
        _library = StateObject(wrappedValue: library ?? PersonalSearchLibrary())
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
            conversationDetail: fullConversation,
            canResume: { session(for: $0).map { SessionResume.canResume($0) } ?? false },
            resume: resume,
            shareTargets: SessionShare.Target.allCases.filter(\.isInstalled),
            share: share)
        .onChange(of: library.selectedID) { _, _ in
            if let record = library.selection, let session = session(for: record) {
                transcriptFocus.perform(.selectSession(id: session.id))
                unified.setFocusedSession(!record.isMetadataOnly ? session : nil)
            } else {
                unified.setFocusedSession(nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openTranscriptFindFromMenu)) { _ in
            transcriptFocus.perform(.openTranscriptFind)
        }
        .onReceive(NotificationCenter.default.publisher(for: .navigateToSessionFromCockpit)) { _ in
            consumePendingConversation()
        }
        .task { consumePendingConversation() }
        .onReceive(coordinator.$results) { sessions in
            guard !library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            library.conversations = visibleSessions(sessions).map(Self.record)
            library.reconcileSelection()
        }
        .onReceive(activeSessions.presenceUpdates.prepend(activeSessions.presences)) { presences in
            library.liveAgents = presences.enumerated().map { index, presence in
                PersonalLiveAgent(id: presence.sessionId ?? presence.sessionLogPath ?? "\(presence.source.rawValue)-\(presence.pid ?? index)",
                                  name: Self.sourceName(presence.source),
                                  project: presence.workspaceRoot.map { URL(fileURLWithPath: $0).lastPathComponent })
            }
            .sorted { ($0.name, $0.project ?? "") < ($1.name, $1.project ?? "") }
        }
        .onReceive(coordinator.$isRunning) { library.isSearchingConversations = $0 }
        .onReceive(coordinator.$databaseNotice) { library.conversationNotice = $0 }
        .onReceive(unified.$allSessions) { sessions in
            let allowed = unified.allowedSearchSources()
            let available = visibleSessions(sessions.filter { allowed.contains($0.source) })
            library.sessionCount = available.count
            library.projects = Self.projects(available)
            library.conversationSources = SessionSourceRegistry.ordered.compactMap { adapter in
                let source = adapter.descriptor.source
                let matches = sessions.filter { $0.source == source }
                guard [.codex, .claude, .cursor, .grok].contains(source) || !matches.isEmpty else { return nil }
                return PersonalConversationSource(id: source.rawValue,
                    name: Self.sourceName(source),
                    count: matches.count, metadataOnlyCount: matches.filter(Self.isMetadataOnly).count,
                    enabled: allowed.contains(source))
            }
            // An active search is restarted on the authoritative dataset revision
            // below. For the empty query, keep the recent list fresh directly.
            if library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showRecent(sessions) }
            consumePendingConversation()
        }
        .onReceive(unified.$allSessions.debounce(for: .seconds(2), scheduler: RunLoop.main)) { sessions in
            library.indexHandovers(in: sessions.lazy.filter { !$0.isHousekeeping }.compactMap(\.cwd))
        }
        .onReceive(unified.$searchDatasetMembershipRevision.dropFirst().debounce(for: .milliseconds(100), scheduler: RunLoop.main)) { _ in
            if !library.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { search(library.query) }
        }
        .onDisappear { coordinator.cancel(); unified.setFocusedSession(nil) }
        .onChange(of: library.includeSubagents) { _, _ in
            library.sessionCount = visibleSessions(unified.allSessions.filter { unified.allowedSearchSources().contains($0.source) }).count
            search(library.query)
        }
    }

    private func visibleSessions(_ sessions: [Session]) -> [Session] {
        sessions.filter { !$0.isHousekeeping && (library.includeSubagents || !$0.isSubagent) }
    }

    static func isMetadataOnly(_ session: Session) -> Bool {
        session.source == .cursor && session.filePath.hasSuffix("/store.db")
            && !CursorACPStoreReader.isACPStore(URL(fileURLWithPath: session.filePath))
    }

    private func showRecent(_ sessions: [Session]) {
        let allowed = unified.allowedSearchSources()
        library.conversations = visibleSessions(sessions.filter { allowed.contains($0.source) })
            .sorted { $0.modifiedAt > $1.modifiedAt }.map(Self.record)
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

    static func sourceName(_ source: SessionSource) -> String {
        source == .cursor ? "Cursor / Cursor CLI" : source.descriptor.shortLabel
    }

    static func record(_ session: Session) -> PersonalSearchRecord {
        var record = PersonalSearchRecord(id: "session:\(session.source.rawValue):\(session.id)", kind: .conversation,
            title: String(session.listTitle.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(160)),
            source: sourceName(session.source), path: session.filePath,
            line: nil, endLine: nil, modified: session.modifiedAt,
            excerpt: session.rowRepoDisplay,
            text: "Select this conversation to read its messages and tool activity here.")
        record.isMetadataOnly = isMetadataOnly(session)
        record.sessionID = session.id
        record.project = session.cwd
        return record
    }

    static func projects(_ sessions: [Session], limit: Int = 8) -> [PersonalProject] {
        Dictionary(grouping: sessions.compactMap(\.cwd).filter { $0.hasPrefix("/") && $0 != "/" && $0 != NSHomeDirectory() }, by: { $0 })
            .map { PersonalProject(path: $0.key, name: URL(fileURLWithPath: $0.key).lastPathComponent, count: $0.value.count) }
            .sorted { ($1.count, $0.name) < ($0.count, $1.name) }
            .prefix(limit).map { $0 }
    }

    private func session(for record: PersonalSearchRecord) -> Session? {
        unified.allSessions.first { record.id == "session:\($0.source.rawValue):\($0.id)" }
    }

    private func preview(_ record: PersonalSearchRecord, query: String) async throws -> PersonalSearchRecord {
        guard let session = session(for: record) else {
            throw PersonalIndexError.unsafeFile("This conversation is no longer in the current archive. Refresh and try again.")
        }
        if record.isMetadataOnly {
            var metadata = record
            metadata.text = "Raphael found this Cursor chat's title and location, but this storage format does not currently provide a readable message transcript.\n\nYou can reveal its local file or resume it in Cursor CLI. Project rules and instructions are separate: use Sources → Add project to include them."
            return metadata
        }
        let store = self.store
        let parsed = await Task.detached(priority: .utility) { await store.parseFull(session: session) }.value
        try Task.checkCancellation()
        guard let parsed else {
            throw PersonalIndexError.unsafeFile("Could not read this conversation. The conversation reader shows the provider's detailed status.")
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
            blocks.append("No matching dialogue excerpt. This result may match its title, metadata, or tool activity. Showing opening messages; read the conversation for the full source.")
        }
        for event in selected {
            guard remaining > 0 else { break }
            let original = event.text ?? ""
            let text = String(original.prefix(remaining))
            remaining -= text.count
            blocks.append("[\(event.kind.rawValue) · event \(event.id)]\n\(text)" + (text.count < original.count ? "\n[excerpt truncated]" : ""))
        }
        if selected.count < (matching.isEmpty ? messages.count : matching.count) || remaining == 0 {
            blocks.append("[Preview limited to 12 messages / 24,000 characters. The conversation reader shows the complete source.]")
        }
        result.text = blocks.isEmpty ? "No user or assistant text is available in this source." : blocks.joined(separator: "\n\n")
        result.excerpt = String((selected.first?.text ?? result.excerpt).prefix(240))
        return result
    }

    private func fullConversation(_ record: PersonalSearchRecord) -> AnyView? {
        guard let session = session(for: record), !record.isMetadataOnly else { return nil }
        return AnyView(
            TranscriptHostView(kind: session.source, selection: session.id, catalog: catalog)
                .environmentObject(transcriptFocus)
                .environmentObject(transcriptSearch)
                .environment(\.embeddedConversationReader, true)
                .id(record.id)
                .task(id: record.id) {
                    guard !Task.isCancelled,
                          library.selectedID == record.id,
                          unified.allowedSearchSources().contains(session.source) else { return }
                    let provider = catalog[session.source]
                    if let current = provider.indexerObject.allSessions.first(where: { $0.id == session.id }),
                       current.events.isEmpty || current.isPartiallyHydrated {
                        provider.handle.reloadFocusedSession(session.id, false, .selection)
                    }
                    unified.setFocusedSession(session)
                }
        )
    }

    private func resume(_ record: PersonalSearchRecord) {
        if let session = session(for: record) { SessionResume.resume(session) }
    }

    private func share(_ record: PersonalSearchRecord, with target: SessionShare.Target) {
        guard let sessionID = record.sessionID else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(SessionShare.prompt(sessionID: sessionID), forType: .string)
        let folder = session(for: record)?.cwd.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
        let command = (folder.map { "cd \(ShellQuoting.quote($0)) && " } ?? "") + ShellQuoting.quoteIfNeeded(target.executable)
        library.shareStatus = "Prompt copied. Opening \(target.name)…"
        Task { @MainActor in
            do {
                try await AgentTerminalLauncher.launch(shellCommand: command, cwd: folder, kind: ResumePreferenceHelpers.resolveTerminalKind())
                library.shareStatus = "Prompt copied. Paste it into \(target.name)."
            } catch {
                library.shareStatus = "Prompt copied, but \(target.name) did not open: \(error.localizedDescription)"
            }
        }
    }

    private func open(_ record: PersonalSearchRecord) {
        library.revealConversation(record)
    }

    /// Notch/deep-link navigation uses the same list and detail panes as search.
    private func consumePendingConversation() {
        guard let pending = CockpitNavigationBridge.load(),
              let session = unified.allSessions.first(where: {
                  (pending.sourceRawValue == nil || $0.source.rawValue == pending.sourceRawValue)
                      && ($0.id == pending.unifiedSessionID || $0.filePath == pending.logPath)
              }) else { return }
        open(Self.record(session))
        CockpitNavigationBridge.clearIfMatching(unifiedSessionID: pending.unifiedSessionID)
    }

}

struct OpenPersonalSearchWindowButton: View {
    var body: some View {
        Button("Search Raphael…") {
            AppWindowRouter.showAgentSessionsWindow()
        }
            .keyboardShortcut("k", modifiers: [.command, .shift])
    }
}

/// A separate query state for the transient panel, sharing the existing local
/// retrieval implementations and source configuration with the main workspace.
@MainActor
final class RaphaelQuickSearchController {
    let library = PersonalSearchLibrary()
    private let unified: UnifiedSessionIndexer
    private let workspace: PersonalSearchLibrary
    private let coordinator: SearchCoordinator
    private var subscriptions = Set<AnyCancellable>()
    private var queryTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var visible = false
    private var activeQuery = ""
    private var lastRefresh: Date?

    init(unified: UnifiedSessionIndexer, catalog: SessionProviderCatalog, workspace: PersonalSearchLibrary) {
        self.unified = unified
        self.workspace = workspace
        let adapters = Dictionary(uniqueKeysWithValues: SessionSourceRegistry.ordered.map {
            ($0.descriptor.source, catalog[$0.descriptor.source].searchAdapter)
        })
        coordinator = SearchCoordinator(store: SearchSessionStore(adapters: adapters))
        library.$query.dropFirst().sink { [weak self] query in self?.scheduleSearch(query) }.store(in: &subscriptions)
        coordinator.$results.sink { [weak self] sessions in
            guard let self, self.visible, self.library.query == self.activeQuery,
                  !self.activeQuery.isEmpty else { return }
            self.library.conversations = self.visibleSessions(sessions).map(PersonalSearchWindow.record)
            self.library.reconcileQuickSelection()
        }.store(in: &subscriptions)
        coordinator.$isRunning.sink { [weak self] in self?.library.isSearchingConversations = $0 }.store(in: &subscriptions)
        unified.$allSessions.debounce(for: .milliseconds(100), scheduler: RunLoop.main).sink { [weak self] sessions in
            guard let self, self.visible else { return }
            self.library.sessionCount = self.visibleSessions(sessions).count
            if self.library.query.isEmpty { self.showRecent() }
        }.store(in: &subscriptions)
    }

    func setVisible(_ visible: Bool) {
        self.visible = visible
        if !visible {
            queryTask?.cancel()
            coordinator.cancel()
            return
        }
        let rootsChanged = library.roots != workspace.roots || library.handoverRoots != workspace.handoverRoots
        library.roots = workspace.roots
        library.handoverRoots = workspace.handoverRoots
        library.includeSubagents = workspace.includeSubagents
        if rootsChanged || lastRefresh == nil || Date().timeIntervalSince(lastRefresh!) > 30 {
            lastRefresh = Date()
            refreshTask?.cancel()
            refreshTask = Task { [weak self] in
                guard let self else { return }
                await self.library.refresh()
                self.library.reconcileQuickSelection()
            }
        }
        scheduleSearch(library.query)
    }

    func open(_ record: PersonalSearchRecord) {
        workspace.revealEvidence(record, query: library.query)
        AppWindowRouter.showAgentSessionsWindow()
    }

    func openLibrary(sources: Bool = false) {
        workspace.scope = .all
        workspace.sourceFilter = "All sources"
        workspace.query = library.query
        workspace.showSources = sources
        AppWindowRouter.showAgentSessionsWindow()
    }

    private func visibleSessions(_ sessions: [Session]) -> [Session] {
        let allowed = unified.allowedSearchSources()
        return sessions.filter { allowed.contains($0.source) && !$0.isHousekeeping && (library.includeSubagents || !$0.isSubagent) }
    }

    private func showRecent() {
        library.conversations = visibleSessions(unified.allSessions)
            .sorted { $0.modifiedAt > $1.modifiedAt }.prefix(100).map(PersonalSearchWindow.record)
        library.reconcileQuickSelection()
    }

    private func scheduleSearch(_ query: String) {
        queryTask?.cancel()
        coordinator.cancel()
        guard visible else { return }
        activeQuery = query
        library.memories = []
        library.conversations = []
        library.selectedID = nil
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { showRecent() }
        else { library.isSearchingConversations = true; library.isSearchingMemories = true }
        queryTask = Task { [weak self] in
            guard let self else { return }
            if !query.isEmpty {
                do { try await Task.sleep(nanoseconds: 180_000_000) } catch { return }
            }
            guard !Task.isCancelled, self.visible, self.library.query == query else { return }
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.coordinator.start(query: query, filters: Filters(query: query), allowed: self.unified.allowedSearchSources(),
                                       enableDeepScan: false, all: self.unified.allSessions)
            }
            await self.library.searchMemory()
            self.library.reconcileQuickSelection()
        }
    }
}

private extension SessionShare.Target {
    var binaryOverride: String? {
        let key = switch self {
        case .claude: ClaudeResumeSettings.Keys.binaryPath
        case .codex: CodexResumeSettings.Keys.binaryOverride
        }
        return UserDefaults.standard.string(forKey: key).flatMap { $0.isEmpty ? nil : $0 }
    }

    var isInstalled: Bool {
        switch self {
        case .claude: CLIBinaryPresence.claudeInstalled(overridePath: binaryOverride)
        case .codex: CLIBinaryPresence.codexInstalled(overridePath: binaryOverride)
        }
    }

    var executable: String { binaryOverride ?? rawValue }
}
