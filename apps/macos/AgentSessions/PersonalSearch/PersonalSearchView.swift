import SwiftUI
import AppKit
import Combine

struct PersonalConversationSource: Identifiable, Equatable {
    let id: String
    let name: String
    let count: Int
    let metadataOnlyCount: Int
    let enabled: Bool
    var searchableCount: Int { max(0, count - metadataOnlyCount) }
}

@MainActor
final class PersonalSearchLibrary: ObservableObject {
    enum Scope: String, CaseIterable { case all = "Everything", conversations = "Conversations", memories = "Memories & notes", instructions = "Instructions" }
    enum Presentation: String, CaseIterable { case results = "Results", graph = "Graph", timeline = "Timeline" }
    private var selectionAwaitingResults: String?
    @Published var query = ""
    @Published var scope: Scope = .all
    @Published var presentation: Presentation = .results
    @Published var sourceFilter = "All sources"
    @Published var selectedID: String?
    @Published var conversations: [PersonalSearchRecord] = []
    @Published var memories: [PersonalSearchRecord] = []
    @Published var roots: [PersonalSearchRoot]
    @Published var report = PersonalIndexReport()
    @Published var isRefreshing = false
    @Published var isSearchingConversations = false
    @Published var isSearchingMemories = false
    @Published var isLoadingPreview = false
    @Published var error: String?
    @Published var previewError: String?
    @Published var conversationNotice: String?
    @Published var selectedPreview: PersonalSearchRecord?
    @Published var sessionCount = 0
    @Published var conversationSources: [PersonalConversationSource] = []
    @Published var includeSubagents = false {
        didSet { defaults.set(includeSubagents, forKey: "PersonalSearch.IncludeSubagents") }
    }
    @Published var showSources = false
    @Published var contextCopied = false
    @Published var shareStatus: String?
    @Published var handoverRoots: [PersonalSearchRoot] = []
    var previewRequestID = UUID()
    private var refreshAgain = false
    private var engine: PersonalMemoryIndex?
    private let indexURL: URL
    private let defaults: UserDefaults
    private let rootsKey = "PersonalSearch.SourceRoots.v1"

    init(indexURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.includeSubagents = defaults.bool(forKey: "PersonalSearch.IncludeSubagents")
        self.indexURL = indexURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Raphael/memories.sqlite")
        if let data = defaults.data(forKey: rootsKey), let saved = try? JSONDecoder().decode([PersonalSearchRoot].self, from: data) {
            roots = saved
        } else {
            roots = PersonalSearchRoot.defaults().filter { FileManager.default.fileExists(atPath: $0.path) }
        }
        addNewGrokDefaults()
    }

    private func addNewGrokDefaults() {
        let additions = PersonalSearchRoot.defaults().filter { $0.name.hasPrefix("Grok ") }
        var changed = false
        for root in additions where FileManager.default.fileExists(atPath: root.path) {
            let key = "PersonalSearch.DefaultAdded.v1:" + root.path
            guard !defaults.bool(forKey: key) else { continue }
            if !roots.contains(where: { $0.path == root.path }) { roots.append(root); changed = true }
            defaults.set(true, forKey: key)
        }
        if changed { saveRoots() }
    }

    var results: [PersonalSearchRecord] {
        let candidates: [PersonalSearchRecord]
        switch scope {
        case .all: candidates = memories + conversations
        case .conversations: candidates = conversations
        case .memories: candidates = memories.filter { $0.kind == .memory }
        case .instructions: candidates = memories.filter { $0.kind == .instruction }
        }
        let filtered = sourceFilter == "All sources" ? candidates : candidates.filter { $0.source == sourceFilter }
        if presentation == .timeline || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return filtered.sorted { $0.modified > $1.modified }
        }
        return filtered
    }

    var selection: PersonalSearchRecord? {
        guard let selectedID else { return nil }
        if let selectedPreview, selectedPreview.id == selectedID { return selectedPreview }
        return results.first { $0.id == selectedID }
    }

    var sources: [String] {
        var names = Set((memories + conversations).map(\.source))
        if sourceFilter != "All sources" { names.insert(sourceFilter) }
        return names.sorted()
    }

    /// Types narrow one search; they never replace its query or browsing state.
    func selectScope(_ newScope: Scope) {
        selectionAwaitingResults = nil
        scope = newScope
        reconcileSelection()
    }

    /// Activity/deep links open their source in the same result list and inspector.
    func revealConversation(_ record: PersonalSearchRecord) {
        revealEvidence(record, query: "")
    }

    var quickResults: [PersonalSearchRecord] { Array(results.prefix(8)) }

    func reconcileQuickSelection() {
        if !quickResults.contains(where: { $0.id == selectedID }) {
            selectedID = quickResults.first?.id
        }
    }

    func moveQuickSelection(_ direction: Int) {
        let records = quickResults
        guard !records.isEmpty else { selectedID = nil; return }
        let current = records.firstIndex { $0.id == selectedID }
        let next = current.map { min(max(0, $0 + direction), records.count - 1) }
            ?? (direction < 0 ? records.count - 1 : 0)
        selectedID = records[next].id
    }

    func revealEvidence(_ record: PersonalSearchRecord, query: String) {
        self.query = query
        scope = .all
        sourceFilter = "All sources"
        presentation = .results
        if record.kind == .conversation {
            if !conversations.contains(where: { $0.id == record.id }) { conversations.insert(record, at: 0) }
        } else if !memories.contains(where: { $0.id == record.id }) { memories.insert(record, at: 0) }
        selectedID = record.id
        selectionAwaitingResults = record.id
        selectedPreview = record
    }

    func refresh() async {
        guard !isRefreshing else { refreshAgain = true; return }
        addNewGrokDefaults()
        isRefreshing = true
        error = nil
        defer { isRefreshing = false }
        repeat {
            refreshAgain = false
            do {
                if engine == nil { engine = try PersonalMemoryIndex(url: indexURL) }
                if let engine { report = try await engine.refresh(roots: roots + handoverRoots) }
                await searchMemory()
            } catch is CancellationError { return }
            catch { self.error = error.localizedDescription }
        } while refreshAgain
    }

    func indexHandovers(in projects: some Sequence<String>) {
        let found = PersonalSearchRoot.handovers(in: projects)
        guard found != handoverRoots else { return }
        handoverRoots = found
        Task { await refresh() }
    }

    func searchMemory() async {
        let requested = query
        isSearchingMemories = true
        defer { if requested == query { isSearchingMemories = false } }
        do {
            let records = try await engine?.search(requested) ?? []
            guard !Task.isCancelled, requested == query else { return }
            memories = records
            reconcileSelection()
        } catch { if requested == query { self.error = error.localizedDescription } }
    }

    func reconcileSelection() {
        // A restored passage may arrive after the other retrieval population.
        // Keep that identity until it arrives or the user makes another choice.
        if let expected = selectionAwaitingResults {
            if selectedID != expected { selectionAwaitingResults = nil }
            else if !results.contains(where: { $0.id == expected }) { return }
            else { selectionAwaitingResults = nil }
        }
        // A recent item is not a deliberate selection. Start with a short guide
        // rather than opening somebody's entire source passage at launch.
        if selectedID == nil && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        if !results.contains(where: { $0.id == selectedID }) {
            selectedID = results.first?.id
            selectedPreview = nil
        }
    }

    func addRoot(mode: PersonalSearchRoot.Mode) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Source"
        panel.message = mode == .notes
            ? "Index Markdown and text notes in this folder. Files remain on your Mac."
            : "Include this project's memories, AGENTS.md, CLAUDE.md, and Cursor .cursor/rules files. Original files stay unchanged."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard path != "/", path != FileManager.default.homeDirectoryForCurrentUser.path else {
            error = "Choose a project or notes folder, rather than the whole home directory or disk."
            return
        }
        guard !roots.contains(where: { $0.path == path }) else { return }
        roots.append(PersonalSearchRoot(path: path, name: url.lastPathComponent, mode: mode))
        saveRoots()
        Task { await refresh() }
    }

    func removeRoot(_ root: PersonalSearchRoot) {
        roots.removeAll { $0.id == root.id }
        if sourceFilter == root.name { sourceFilter = "All sources" }
        saveRoots()
        Task { await refresh() }
    }

    private func saveRoots() {
        if let data = try? JSONEncoder().encode(roots) { defaults.set(data, forKey: rootsKey) }
    }
}

struct PersonalSearchView: View {
    @ObservedObject var library: PersonalSearchLibrary
    var searchConversations: (String) -> Void = { _ in }
    var resolveConversation: (PersonalSearchRecord, String) async throws -> PersonalSearchRecord = { record, _ in record }
    var conversationDetail: (PersonalSearchRecord) -> AnyView? = { _ in nil }
    var shareTargets: [SessionShare.Target] = []
    var share: (PersonalSearchRecord, SessionShare.Target) -> Void = { _, _ in }

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
        } content: {
            workspace.navigationSplitViewColumnWidth(min: 340, ideal: 400)
        } detail: {
            if library.presentation == .graph { graphDetail } else { inspector }
        }
        .searchable(text: $library.query, placement: .toolbar, prompt: "Search conversations, memories and instructions")
        .onSubmit(of: .search) {
            searchConversations(library.query)
            Task { await library.searchMemory() }
        }
        .tint(RaphaelIdentity.accent)
        .frame(minWidth: 960, minHeight: 600)
        .task { await library.refresh() }
        .task(id: library.query) {
            do { try await Task.sleep(nanoseconds: 220_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            searchConversations(library.query)
            await library.searchMemory()
        }
        .task(id: library.query + "\u{0}" + (library.selectedID ?? "")) {
            let requestID = UUID()
            library.previewRequestID = requestID
            library.contextCopied = false
            library.shareStatus = nil
            library.selectedPreview = nil
            library.previewError = nil
            library.isLoadingPreview = false
            guard let record = library.selection, record.kind == .conversation else { return }
            library.isLoadingPreview = true
            defer { if library.previewRequestID == requestID { library.isLoadingPreview = false } }
            do {
                let preview = try await resolveConversation(record, library.query)
                guard !Task.isCancelled, library.selectedID == record.id, library.previewRequestID == requestID else { return }
                library.selectedPreview = preview
            } catch {
                guard !Task.isCancelled, library.selectedID == record.id, library.previewRequestID == requestID else { return }
                library.previewError = error.localizedDescription
            }
        }
        .onChange(of: library.scope) { _, _ in library.reconcileSelection() }
        .onChange(of: library.sourceFilter) { _, _ in library.reconcileSelection() }
        .sheet(isPresented: $library.showSources) { sourceSheet }
    }

    private var sidebar: some View {
        List {
            Section {
                ForEach(PersonalSearchLibrary.Scope.allCases, id: \.self) { scope in
                    sidebarRow(scope.rawValue, systemImage: scopeIcon(scope), count: count(scope),
                               selected: library.scope == scope && library.presentation != .graph) {
                        library.presentation = .results
                        library.selectScope(scope)
                    }
                }
                sidebarRow("Graph", systemImage: "point.3.connected.trianglepath.dotted", count: nil,
                           selected: library.presentation == .graph) {
                    library.presentation = .graph
                }
            }
            if !library.sources.isEmpty {
                Section("Sources") {
                    ForEach(library.sources, id: \.self) { source in
                        Button {
                            library.sourceFilter = library.sourceFilter == source ? "All sources" : source
                        } label: {
                            HStack(spacing: LayoutTokens.sm) {
                                Circle().fill(RaphaelIdentity.agentColor(source)).frame(width: 8, height: 8)
                                Text(source).lineLimit(1)
                                Spacer(minLength: 0)
                                if library.sourceFilter == source {
                                    Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(RaphaelIdentity.accent)
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top) {
            HStack(spacing: LayoutTokens.sm) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                Text("Raphael").font(RaphaelIdentity.wordmark(size: 19))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LayoutTokens.lg).padding(.top, LayoutTokens.xs).padding(.bottom, LayoutTokens.sm)
            .accessibilityElement(children: .combine)
        }
        .safeAreaInset(edge: .bottom) { sidebarFooter }
    }

    private func sidebarRow(_ title: String, systemImage: String, count: Int?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: LayoutTokens.sm) {
                Image(systemName: systemImage).foregroundStyle(RaphaelIdentity.accent).frame(width: 18)
                Text(title)
                Spacer(minLength: 0)
                if let count { Text("\(count)").font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .padding(.vertical, 3).padding(.horizontal, LayoutTokens.xs)
            .background(selected ? RaphaelIdentity.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .fontWeight(selected ? .medium : .regular)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func count(_ scope: PersonalSearchLibrary.Scope) -> Int {
        switch scope {
        case .all: return library.sessionCount + library.report.files
        case .conversations: return library.sessionCount
        case .memories: return library.memories.filter { $0.kind == .memory }.count
        case .instructions: return library.memories.filter { $0.kind == .instruction }.count
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
            Divider()
            HStack(spacing: LayoutTokens.sm) {
                if library.isRefreshing || library.isSearchingConversations || library.isSearchingMemories {
                    ProgressView().controlSize(.small)
                    Text(library.isRefreshing ? "Indexing…" : "Searching…")
                } else if let error = library.error {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(error).lineLimit(1).help(error)
                } else {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                    Text("Stays on this Mac")
                }
                Spacer(minLength: 0)
                Menu {
                    Button("Add project…", systemImage: "folder.badge.plus") { library.addRoot(mode: .agentFiles) }
                    Button("Add notes…", systemImage: "note.text.badge.plus") { library.addRoot(mode: .notes) }
                    Divider()
                    Button("Sources…", systemImage: "externaldrive") { library.showSources = true }
                    Button("Re-index memory files", systemImage: "arrow.clockwise") {
                        searchConversations(library.query)
                        Task { await library.refresh() }
                    }
                } label: {
                    Image(systemName: library.report.warnings.isEmpty && library.conversationNotice == nil ? "plus.circle" : "exclamationmark.circle")
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(library.isRefreshing)
            }
            .font(.caption).foregroundStyle(.secondary)
            .padding(.horizontal, LayoutTokens.md).padding(.bottom, LayoutTokens.sm)
        }
    }

    private var workspace: some View {
        Group {
            if library.results.isEmpty {
                emptyResults
            } else {
                List(selection: $library.selectedID) {
                    ForEach(library.results) { record in resultRow(record).tag(record.id) }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle(library.scope.rawValue)
        .navigationSubtitle(library.query.isEmpty ? "Recently updated" : "\(library.results.count) \(library.results.count == 1 ? "result" : "results")")
    }

    private var emptyResults: some View {
        ContentUnavailableView {
            Label(library.isRefreshing || library.isSearchingConversations ? "Searching" : library.query.isEmpty ? "Nothing here yet" : "No results",
                  systemImage: "magnifyingglass")
        } description: {
            Text(library.query.isEmpty ? "Saved conversations appear here. Add a project for its memories and instructions." : "Try another word or a quoted phrase.")
        } actions: {
            if library.query.isEmpty { Button("Add project…") { library.addRoot(mode: .agentFiles) } }
        }
    }

    private func resultRow(_ record: PersonalSearchRecord) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LayoutTokens.sm) {
            Circle().fill(dotColor(record)).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(highlighted(record.title)).font(.body.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: LayoutTokens.sm)
                    Text(record.modified, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(highlighted(record.excerpt)).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                Text(record.kind == .conversation ? record.source : record.kind.rawValue + " · " + record.source)
                    .font(.caption).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }

    private func dotColor(_ record: PersonalSearchRecord) -> Color {
        record.kind == .conversation ? RaphaelIdentity.agentColor(record.source) : personalSourceColor(record.kind)
    }

    private func highlighted(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        let terms = library.query.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 1 }
        for term in terms {
            var cursor = attributed.startIndex
            while cursor < attributed.endIndex, let range = attributed[cursor...].range(of: term, options: .caseInsensitive) {
                attributed[range].backgroundColor = RaphaelIdentity.accent.opacity(0.2)
                attributed[range].foregroundColor = .primary
                cursor = range.upperBound
            }
        }
        return attributed
    }

    private var graphDetail: some View {
        RaphaelGraphView(library: library)
            .overlay(alignment: .bottomLeading) {
                if let record = library.selection {
                    VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                        Text(record.title).font(.headline).lineLimit(2)
                        Label(record.source, systemImage: "circle.fill").labelStyle(AgentDotLabelStyle(color: dotColor(record)))
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Open", systemImage: "arrow.up.forward") { library.presentation = .results }
                            .buttonStyle(.borderless).font(.callout.weight(.medium))
                    }
                    .padding(LayoutTokens.md)
                    .frame(maxWidth: 300, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    .padding(LayoutTokens.lg).padding(.bottom, 44)
                    .toolbar { inspectorActions(record) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: library.selectedID)
    }

    private var inspector: some View {
        Group {
            if let record = library.selection {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                        Text(record.title).font(.title2.weight(.bold)).lineLimit(3).textSelection(.enabled)
                        HStack(spacing: LayoutTokens.md) {
                            Label(record.source, systemImage: "circle.fill").labelStyle(AgentDotLabelStyle(color: dotColor(record)))
                            Text(record.modified, format: .dateTime.day().month().hour().minute())
                            if record.isMetadataOnly { Text("Title only") }
                        }
                        .font(.callout).foregroundStyle(.secondary)
                        Text(record.citation).font(.caption.monospaced()).foregroundStyle(.tertiary)
                            .textSelection(.enabled).lineLimit(2)
                        if let status = library.shareStatus {
                            Label(status, systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, LayoutTokens.xl).padding(.vertical, LayoutTokens.lg)
                    if record.kind == .conversation, !record.isMetadataOnly, let detail = conversationDetail(record) {
                        detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity).clipped()
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: LayoutTokens.md) {
                                if library.isLoadingPreview { ProgressView("Reading conversation…") }
                                if let message = library.previewError { Text(message).foregroundStyle(.orange) }
                                Text(record.text).font(.body).lineSpacing(3).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.horizontal, LayoutTokens.xl).padding(.bottom, LayoutTokens.xl)
                        }
                    }
                }
                .toolbar { inspectorActions(record) }
            } else {
                ContentUnavailableView {
                    Label("Find your way back", systemImage: "doc.text.magnifyingglass")
                } description: {
                    Text("Search for a word you remember, then pick a result to read the original.")
                }
            }
        }
        .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        .background(Surface.paper)
    }

    @ToolbarContentBuilder
    private func inspectorActions(_ record: PersonalSearchRecord) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Reveal in Finder", systemImage: "folder") { NSWorkspace.shared.selectFile(record.path, inFileViewerRootedAtPath: "") }
                .help("Reveal in Finder")
            Button(library.contextCopied ? "Copied" : "Copy with source", systemImage: library.contextCopied ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(record.contextPacket, forType: .string)
                library.contextCopied = true
            }
            .help("Copy this passage with its source")
            .disabled(library.isLoadingPreview || library.previewError != nil || record.isMetadataOnly)
            if record.sessionID != nil, !shareTargets.isEmpty {
                Menu {
                    Section("Hand this session to") {
                        ForEach(shareTargets) { target in Button(target.name) { share(record, target) } }
                    }
                } label: {
                    Label("Share with…", systemImage: "square.and.arrow.up")
                }
                .help("Copy a prompt that names this session, then open the agent. It reads the session through Raphael.")
            }
        }
    }

    private var sourceSheet: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.lg) {
            Text("Your sources").font(.title2.weight(.semibold))
            Text("Raphael reads saved conversations and context files from this Mac. No provider sign-in or AI request is needed. Add a project or notes folder; originals stay unchanged.")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutTokens.md) {
                    if let notice = library.conversationNotice {
                        Label(notice, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                    }
                    Text("SAVED CONVERSATIONS ON THIS MAC").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(library.conversationSources) { source in
                        HStack(alignment: .top) {
                            Image(systemName: source.enabled ? "bubble.left.and.bubble.right" : "pause.circle").foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                Text(source.name).font(.headline)
                                Text(!source.enabled ? "Disabled in Settings → Agents" : source.count == 0 ? "No saved history found" : "\(source.searchableCount) transcripts · \(source.metadataOnlyCount) title-only records")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    DisclosureGroup("About Cursor CLI coverage") {
                        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                            Text("Cursor CLI transcripts and supported ACP sessions are searchable. Older chat databases may supply only a title and location; those results are labelled Title only.")
                            Text("For project context, add the project folder: Raphael reads AGENTS.md, CLAUDE.md, and .cursor/rules. Cursor User Rules and cloud memories are not imported automatically.")
                        }.font(.callout).foregroundStyle(.secondary).padding(.top, LayoutTokens.sm)
                    }
                    Divider()
                    Text("MEMORIES, INSTRUCTIONS & NOTES").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if library.roots.isEmpty { Text("Add a project to include its memory and rules files.").font(.callout).foregroundStyle(.secondary) }
                    ForEach(library.roots) { root in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                Text(root.name).font(.headline)
                                Text(root.path).font(.caption.monospaced()).textSelection(.enabled)
                                Text(root.mode == .notes ? "Markdown and text notes" : "Memory files and project instructions, including Cursor rules").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Remove") { library.removeRoot(root) }.disabled(library.isRefreshing)
                        }
                        Divider()
                    }
                    ForEach(Array(library.report.warnings.enumerated()), id: \.offset) { _, warning in
                        Label(warning, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
                    }
                    Divider()
                    Toggle("Include agent sub-sessions", isOn: $library.includeSubagents)
                        .help("Include internal reviews and background agent conversations in search results.")
                }
            }
            HStack {
                Button("Add project…") { library.addRoot(mode: .agentFiles) }.disabled(library.isRefreshing)
                Button("Add notes…") { library.addRoot(mode: .notes) }.disabled(library.isRefreshing)
                Spacer()
                Button("Done") { library.showSources = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(LayoutTokens.xl).frame(width: 680, height: 600)
    }

    private func scopeIcon(_ scope: PersonalSearchLibrary.Scope) -> String {
        switch scope {
        case .all: return "square.grid.2x2"
        case .conversations: return "bubble.left.and.bubble.right"
        case .memories: return "book.closed"
        case .instructions: return "list.bullet.rectangle"
        }
    }
}

private struct AgentDotLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            configuration.title
        }
    }
}

private func personalSourceColor(_ kind: PersonalSourceKind) -> Color {
    switch kind { case .memory: return .teal; case .instruction: return .orange; case .conversation: return .blue }
}

/// The compact search surface used by the notch. Retrieval remains in the same
/// local memory index and provider search coordinator as the main workspace.
struct RaphaelQuickSearchView: View {
    @ObservedObject var library: PersonalSearchLibrary
    var onOpen: (PersonalSearchRecord) -> Void
    var onOpenLibrary: () -> Void
    var onSources: () -> Void
    var onDismiss: () -> Void
    @Environment(\.quickSearchFocusRequest) private var focusRequest
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: LayoutTokens.md) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                TextField("Search memories, files, and conversations", text: $library.query)
                    .font(.title3).textFieldStyle(.plain).focused($fieldFocused)
                    .accessibilityLabel("Quick search your local memory")
                    .onSubmit { openSelection() }
                    .onExitCommand { onDismiss() }
                if !library.query.isEmpty {
                    Button { library.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).help("Clear quick search")
                }
                Button(action: onDismiss) { Image(systemName: "escape") }
                    .buttonStyle(.plain).help("Close quick search")
            }.padding(LayoutTokens.lg).frame(height: 64)
            Divider()
            if library.quickResults.isEmpty {
                VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                    if library.isRefreshing || library.isSearchingMemories || library.isSearchingConversations {
                        ProgressView("Searching this Mac…").controlSize(.small)
                    } else {
                        Text(library.query.isEmpty ? "Your memory, a few words away" : "No matching local records")
                            .font(.headline)
                        Text(library.query.isEmpty ? "Type something you remember. Raphael searches local memories, project instructions, notes, and saved chats." : "Try a name, a project, or a short phrase. You can add more folders from Sources.")
                            .font(.callout).foregroundStyle(.secondary)
                        Button("Add sources…", action: onSources).buttonStyle(.link)
                    }
                    if let error = library.error { Text(error).font(.caption).foregroundStyle(.orange) }
                }.frame(maxWidth: .infinity, minHeight: 130, alignment: .leading).padding(LayoutTokens.lg)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(library.query.isEmpty ? "RECENTLY UPDATED" : "MATCHES")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        if library.isSearchingMemories || library.isSearchingConversations {
                            ProgressView().controlSize(.mini)
                        }
                    }.padding(.horizontal, LayoutTokens.md).padding(.vertical, LayoutTokens.sm)
                    ForEach(library.quickResults) { record in
                        Button { onOpen(record) } label: {
                            HStack(spacing: LayoutTokens.md) {
                                Image(systemName: record.kind == .conversation ? "bubble.left.and.bubble.right" : "doc.text")
                                    .foregroundStyle(.secondary).frame(width: 20)
                                VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                    Text(record.title).font(.callout.weight(.medium)).lineLimit(1)
                                    Text("\(record.source) · \(record.isMetadataOnly ? "Title only" : record.kind.rawValue)")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: LayoutTokens.sm)
                                if library.selectedID == record.id {
                                    Image(systemName: "return").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.horizontal, LayoutTokens.md).frame(height: 50)
                                .contentShape(Rectangle())
                                .background(library.selectedID == record.id ? RaphaelIdentity.accent.opacity(0.2) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                        }.buttonStyle(.plain).accessibilityLabel("Open \(record.title), \(record.source)")
                    }
                }.padding(.horizontal, LayoutTokens.sm).padding(.bottom, LayoutTokens.sm)
            }
            Divider()
            HStack(spacing: LayoutTokens.md) {
                Text("↑↓ Select   ↵ Open   esc Close").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Open Raphael", action: onOpenLibrary).buttonStyle(.link).font(.caption)
            }.padding(LayoutTokens.md)
        }
        .frame(width: 620)
        .tint(RaphaelIdentity.accent)
        .onChange(of: focusRequest, initial: true) { _, request in
            if request > 0 { fieldFocused = true }
        }
        .onChange(of: library.quickResults.map(\.id)) { _, _ in library.reconcileQuickSelection() }
    }

    private func openSelection() {
        if let record = library.quickResults.first(where: { $0.id == library.selectedID }) ?? library.quickResults.first {
            onOpen(record)
        }
    }
}
