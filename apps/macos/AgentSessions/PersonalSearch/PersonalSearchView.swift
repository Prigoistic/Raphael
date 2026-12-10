import SwiftUI
import AppKit
import Combine

/// An agent with sessions open right now, as the live feed reports them.
struct PersonalLiveAgent: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let count: Int
}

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
    @Published var liveAgents: [PersonalLiveAgent] = []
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
        moveSelection(direction, among: quickResults)
    }

    func moveSelection(_ direction: Int, among records: [PersonalSearchRecord]) {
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
    var canResume: (PersonalSearchRecord) -> Bool = { _ in false }
    var resume: (PersonalSearchRecord) -> Void = { _ in }
    var shareTargets: [SessionShare.Target] = []
    var share: (PersonalSearchRecord, SessionShare.Target) -> Void = { _, _ in }
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } content: {
            workspace.navigationSplitViewColumnWidth(min: 320, ideal: 370)
        } detail: {
            if library.presentation == .graph { graphDetail } else { inspector }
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

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                RaphaelWordmark(writes: true)
                    .frame(height: 64, alignment: .leading)
                    .padding(.leading, -6).padding(.bottom, LayoutTokens.md)
                sidebarRow("Search", count: nil, selected: isShowing([.all, .instructions])) { show(.all) }
                sidebarRow("Conversations", count: library.sessionCount, selected: isShowing([.conversations])) { show(.conversations) }
                sidebarRow("Memory", count: count(.memories), selected: isShowing([.memories])) { show(.memories) }
                sidebarRow("Graph", count: nil, selected: library.presentation == .graph) { library.presentation = .graph }
                if !library.liveAgents.isEmpty {
                    sidebarHeading("Live now")
                    ForEach(library.liveAgents) { agent in
                        sidebarRow(agent.name, dot: RaphaelIdentity.agentColor(agent.name), count: agent.count,
                                   selected: library.sourceFilter == agent.name) {
                            library.sourceFilter = library.sourceFilter == agent.name ? "All sources" : agent.name
                        }
                    }
                }
                if !library.sources.isEmpty {
                    sidebarHeading("Sources")
                    ForEach(library.sources, id: \.self) { source in
                        sidebarRow(source, dot: RaphaelIdentity.agentColor(source), count: nil, selected: library.sourceFilter == source) {
                            library.sourceFilter = library.sourceFilter == source ? "All sources" : source
                        }
                    }
                }
            }
            .padding(.horizontal, LayoutTokens.md).padding(.top, LayoutTokens.xs).padding(.bottom, LayoutTokens.lg)
        }
        .scrollIndicators(.never)
        .safeAreaInset(edge: .bottom) { sidebarFooter }
        .foregroundStyle(Surface.sidebarText)
        .environment(\.colorScheme, .dark)
        .background(Surface.sidebar.ignoresSafeArea())
    }

    private func isShowing(_ scopes: Set<PersonalSearchLibrary.Scope>) -> Bool {
        library.presentation != .graph && scopes.contains(library.scope)
    }

    private func show(_ scope: PersonalSearchLibrary.Scope) {
        library.presentation = .results
        library.selectScope(scope)
    }

    private func sidebarHeading(_ title: String) -> some View {
        Text(title)
            .font(RaphaelType.font(13, .italic))
            .foregroundStyle(Surface.sidebarText.opacity(0.5))
            .padding(.top, LayoutTokens.lg).padding(.bottom, LayoutTokens.xs).padding(.leading, LayoutTokens.sm)
    }

    private func sidebarRow(_ title: String, dot: Color? = nil, count: Int?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: LayoutTokens.sm) {
                if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                if let count { Text("\(count)").font(RaphaelType.font(12)).monospacedDigit().foregroundStyle(Surface.sidebarText.opacity(0.45)) }
            }
            .font(RaphaelType.font(16))
            .foregroundStyle(Surface.sidebarText.opacity(selected ? 1 : 0.85))
            .padding(.vertical, 5).padding(.horizontal, LayoutTokens.sm)
            .background(selected ? RaphaelIdentity.gold.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
        HStack(spacing: LayoutTokens.sm) {
            if library.isRefreshing || library.isSearchingConversations || library.isSearchingMemories {
                ProgressView().controlSize(.small)
                Text(library.isRefreshing ? "Indexing…" : "Searching…")
            } else if let error = library.error {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(RaphaelIdentity.gold)
                Text(error).lineLimit(1).help(error)
            } else {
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
        .font(RaphaelType.font(13, .italic))
        .foregroundStyle(Surface.sidebarText.opacity(0.55))
        .padding(.horizontal, LayoutTokens.lg).padding(.vertical, LayoutTokens.sm)
        .background(Surface.sidebar)
    }

    // MARK: Results

    private var workspace: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchField
            scopeChips
            if library.results.isEmpty { emptyResults } else { resultList }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Surface.list)
        .navigationTitle(library.scope.rawValue)
        .navigationSubtitle(library.query.isEmpty ? "Recently updated" : "\(library.results.count) \(library.results.count == 1 ? "result" : "results")")
    }

    private var searchField: some View {
        HStack(spacing: LayoutTokens.sm) {
            TextField("Search", text: $library.query, prompt: Text("Search your memory"))
                .textFieldStyle(.plain)
                .font(RaphaelType.font(21, .italic))
                .foregroundStyle(Surface.ink)
                .focused($searchFocused)
                .accessibilityLabel("Search conversations, memories and instructions")
                .onSubmit {
                    searchConversations(library.query)
                    Task { await library.searchMemory() }
                }
                .onKeyPress(.downArrow) { library.moveSelection(1, among: library.results); return .handled }
                .onKeyPress(.upArrow) { library.moveSelection(-1, among: library.results); return .handled }
            if !library.query.isEmpty {
                Button { library.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(Surface.inkSoft).help("Clear search")
            }
        }
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Surface.ink).frame(height: 1.5) }
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, LayoutTokens.sm + 2)
        .onAppear { searchFocused = true }
    }

    private var scopeChips: some View {
        HStack(spacing: 6) {
            ForEach([(PersonalSearchLibrary.Scope.all, "All"), (.conversations, "Conversations"), (.memories, "Memory"), (.instructions, "Instructions")], id: \.0) { scope, title in
                let on = library.scope == scope
                Button { library.selectScope(scope) } label: {
                    Text(title)
                        .font(RaphaelType.font(13))
                        .foregroundStyle(on ? Surface.list : Surface.ink)
                        .padding(.horizontal, 9).padding(.vertical, 2)
                        .background(on ? Surface.ink : .clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(Surface.ink.opacity(on ? 0 : 0.25), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 18).padding(.bottom, LayoutTokens.md)
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(library.results) { record in resultRow(record).id(record.id) }
                }
            }
            .onChange(of: library.selectedID) { _, id in
                if let id { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) } }
            }
        }
    }

    private var emptyResults: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
            Text(library.isRefreshing || library.isSearchingConversations ? "Searching…" : library.query.isEmpty ? "Nothing here yet" : "No results")
                .font(RaphaelType.font(19, .medium)).foregroundStyle(Surface.ink)
            Text(library.query.isEmpty ? "Saved conversations appear here. Add a project for its memories and instructions." : "Try another word or a quoted phrase.")
                .font(RaphaelType.font(14.5)).foregroundStyle(Surface.inkSoft)
            if library.query.isEmpty {
                Button("Add project…") { library.addRoot(mode: .agentFiles) }
                    .buttonStyle(.plain).font(RaphaelType.font(14.5, .italic)).foregroundStyle(RaphaelIdentity.accent)
            }
        }
        .padding(.horizontal, 20).padding(.top, LayoutTokens.lg)
    }

    private func resultRow(_ record: PersonalSearchRecord) -> some View {
        let selected = library.selectedID == record.id
        return Button { library.selectedID = record.id } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(highlighted(record.title)).font(RaphaelType.font(16.5, .medium)).foregroundStyle(Surface.ink).lineLimit(2)
                if !record.excerpt.isEmpty {
                    Text(highlighted(record.excerpt)).font(RaphaelType.font(14)).foregroundStyle(Surface.inkSoft).lineLimit(2)
                }
                HStack(spacing: 6) {
                    KindDot(color: dotColor(record))
                    Text("\(meta(record)) · \(record.modified, format: .relative(presentation: .named))")
                }
                .font(RaphaelType.font(12.5)).foregroundStyle(Surface.ink.opacity(0.5)).lineLimit(1)
                .padding(.top, 1)
            }
            .padding(.vertical, 11).padding(.leading, 20).padding(.trailing, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? RaphaelIdentity.gold.opacity(0.22) : .clear)
            .overlay(alignment: .leading) {
                if selected { Rectangle().fill(RaphaelIdentity.accent).frame(width: 3).padding(.vertical, 8) }
            }
            .overlay(alignment: .top) { Rectangle().fill(Surface.hairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func meta(_ record: PersonalSearchRecord) -> String {
        record.kind == .conversation ? record.source : record.kind.rawValue + " · " + record.source
    }

    private func dotColor(_ record: PersonalSearchRecord) -> Color {
        record.kind == .conversation ? RaphaelIdentity.agentColor(record.source) : personalSourceColor(record.kind)
    }

    /// Matched words carry a vermilion chalk band.
    private func highlighted(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        let terms = library.query.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 1 }
        for term in terms {
            var cursor = attributed.startIndex
            while cursor < attributed.endIndex, let range = attributed[cursor...].range(of: term, options: .caseInsensitive) {
                attributed[range].backgroundColor = RaphaelIdentity.accent.opacity(0.24)
                cursor = range.upperBound
            }
        }
        return attributed
    }

    // MARK: Detail

    private var graphDetail: some View {
        RaphaelGraphView(library: library)
            .overlay(alignment: .bottomLeading) {
                if let record = library.selection {
                    VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                        Text(record.title).font(RaphaelType.font(17, .medium)).foregroundStyle(Surface.ink).lineLimit(2)
                        HStack(spacing: 6) { KindDot(color: dotColor(record)); Text(record.source) }
                            .font(RaphaelType.font(13, .italic)).foregroundStyle(Surface.inkSoft)
                        Button { library.presentation = .results } label: { SmallCapsLabel("Open") }.buttonStyle(.plain)
                    }
                    .padding(LayoutTokens.md)
                    .frame(maxWidth: 300, alignment: .leading)
                    .background(Surface.paper, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Surface.hairline, lineWidth: 1))
                    .padding(LayoutTokens.lg).padding(.bottom, 44)
                    .toolbar { inspectorActions(record) }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: library.selectedID)
    }

    private var inspector: some View {
        Group {
            if let record = library.selection {
                VStack(alignment: .leading, spacing: 0) {
                    detailHeader(record)
                    RaphaelLocalGraphView(library: library, record: record)
                        .frame(height: 290)
                        .overlay(alignment: .bottom) { Rectangle().fill(Surface.hairline).frame(height: 1) }
                    if record.kind == .conversation, !record.isMetadataOnly, let detail = conversationDetail(record) {
                        detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity).clipped()
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: LayoutTokens.md) {
                                if library.isLoadingPreview { ProgressView("Reading conversation…") }
                                if let message = library.previewError { Text(message).foregroundStyle(RaphaelIdentity.accent) }
                                Text(record.text).font(RaphaelType.font(15.5)).foregroundStyle(Surface.ink).lineSpacing(4).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.horizontal, 26).padding(.vertical, LayoutTokens.lg)
                        }
                    }
                }
                .toolbar { inspectorActions(record) }
            } else {
                VStack(spacing: LayoutTokens.sm) {
                    Text("Find your way back").font(RaphaelType.font(24, .medium)).foregroundStyle(Surface.ink)
                    Text("Search for a word you remember, then pick a result to read the original.")
                        .font(RaphaelType.font(15, .italic)).foregroundStyle(Surface.inkSoft).multilineTextAlignment(.center)
                }
                .padding(LayoutTokens.xl)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        .background(Surface.paper)
    }

    private func detailHeader(_ record: PersonalSearchRecord) -> some View {
        VStack(alignment: .leading, spacing: LayoutTokens.xs) {
            HStack(alignment: .firstTextBaseline, spacing: LayoutTokens.lg) {
                Text(record.title).font(RaphaelType.font(22, .medium)).foregroundStyle(Surface.ink).lineLimit(2).textSelection(.enabled)
                Spacer(minLength: 0)
                if canResume(record) {
                    Button { resume(record) } label: { SmallCapsLabel("Resume") }
                        .buttonStyle(.plain).help("Resume this session in its original CLI")
                }
                if record.sessionID != nil, !shareTargets.isEmpty { shareMenu(record) { SmallCapsLabel("Share with…") } }
            }
            HStack(spacing: 6) {
                KindDot(color: dotColor(record))
                Text(record.source)
                Text("·")
                Text(record.modified, format: .dateTime.day().month().hour().minute())
                if record.isMetadataOnly { Text("· title only") }
                if let status = library.shareStatus { Text("· " + status).foregroundStyle(RaphaelIdentity.accent) }
            }
            .font(RaphaelType.font(13, .italic)).foregroundStyle(Surface.inkSoft).lineLimit(1)
            .help(record.citation)
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, LayoutTokens.xs)
    }

    private func shareMenu(_ record: PersonalSearchRecord, @ViewBuilder label: () -> some View) -> some View {
        Menu {
            Section("Hand this session to") {
                ForEach(shareTargets) { target in Button(target.name) { share(record, target) } }
            }
        } label: { label() }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Copy a prompt that names this session, then open the agent. It reads the session through Raphael.")
    }

    @ToolbarContentBuilder
    private func inspectorActions(_ record: PersonalSearchRecord) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if canResume(record) {
                Button("Resume", systemImage: "play") { resume(record) }.help("Resume this session in its original CLI")
            }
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
                shareMenu(record) { Label("Share with…", systemImage: "square.and.arrow.up") }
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

}

private struct KindDot: View {
    let color: Color
    var body: some View {
        Circle().fill(color).overlay(Circle().strokeBorder(Surface.ink.opacity(0.3), lineWidth: 0.5)).frame(width: 7, height: 7)
    }
}

/// The detail header's vermilion small-caps actions.
private struct SmallCapsLabel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title.uppercased()).font(RaphaelType.font(12.5, .medium)).tracking(1.1).foregroundStyle(RaphaelIdentity.accent)
    }
}

private func personalSourceColor(_ kind: PersonalSourceKind) -> Color {
    switch kind {
    case .memory: return Color(nsColor: RaphaelPalette.bone)
    case .instruction: return RaphaelIdentity.gold
    case .conversation: return Surface.inkSoft
    }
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
