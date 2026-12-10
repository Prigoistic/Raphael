import SwiftUI
import AppKit
import Combine

/// A session open right now, as the live feed reports it.
struct PersonalLiveAgent: Identifiable, Equatable {
    let id: String
    let name: String
    let project: String?
}

/// A folder agents worked in, with how many visible sessions ran there.
struct PersonalProject: Identifiable, Equatable {
    var id: String { path }
    let path: String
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
    @Published var projects: [PersonalProject] = []
    @Published var projectFilter: String?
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
        var filtered = sourceFilter == "All sources" ? candidates : candidates.filter { $0.source == sourceFilter }
        if let projectFilter { filtered = filtered.filter { $0.belongs(toProject: projectFilter) } }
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
        projectFilter = nil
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
    @State private var showsInspector = true

    static let sidebarWidth: CGFloat = 248
    static let listWidth: CGFloat = 304
    static let inspectorWidth: CGFloat = 296

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 220, ideal: Self.sidebarWidth, max: 300)
        } content: {
            resultColumn.navigationSplitViewColumnWidth(min: 260, ideal: Self.listWidth, max: 420)
        } detail: {
            detail
        }
        .tint(RaphaelIdentity.accent)
        .frame(minWidth: 1040, minHeight: 600)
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
        .onChange(of: library.projectFilter) { _, _ in library.reconcileSelection() }
        .sheet(isPresented: $library.showSources) { sourceSheet }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RaphaelBrand().foregroundStyle(Ink.primary)
                    .padding(.horizontal, LayoutTokens.sm).padding(.bottom, LayoutTokens.lg)
                searchField.padding(.bottom, LayoutTokens.lg)
                VStack(spacing: 2) {
                    navRow("Results", icon: "magnifyingglass", count: library.presentation == .graph ? nil : library.results.count,
                           selected: isShowing([.all])) { show(.all) }
                    navRow("Conversations", icon: "bubble.left", count: library.sessionCount, selected: isShowing([.conversations])) { show(.conversations) }
                    navRow("Memory", icon: "doc", count: count(.memories), selected: isShowing([.memories])) { show(.memories) }
                    navRow("Instructions", icon: "text.book.closed", count: count(.instructions), selected: isShowing([.instructions])) { show(.instructions) }
                    navRow("Graph", icon: "point.3.connected.trianglepath.dotted", count: nil,
                           selected: library.presentation == .graph) { library.presentation = .graph }
                }
                if !library.projects.isEmpty {
                    sidebarHeading("Projects")
                    VStack(spacing: 2) {
                        ForEach(library.projects) { project in
                            navRow(project.name, count: project.count, selected: library.projectFilter == project.path) {
                                library.projectFilter = library.projectFilter == project.path ? nil : project.path
                            }
                            .help(project.path)
                        }
                    }
                }
                if !library.liveAgents.isEmpty {
                    sidebarHeading("Running now")
                    VStack(spacing: 2) {
                        ForEach(library.liveAgents) { agent in
                            navRow(agent.name, dot: RaphaelIdentity.agentColor(agent.name), trailing: agent.project,
                                   selected: library.sourceFilter == agent.name) {
                                library.sourceFilter = library.sourceFilter == agent.name ? "All sources" : agent.name
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, LayoutTokens.md).padding(.top, LayoutTokens.lg).padding(.bottom, LayoutTokens.xl)
        }
        .scrollIndicators(.never)
        .safeAreaInset(edge: .bottom) { sidebarFooter }
        .background(Surface.deepest.ignoresSafeArea())
    }

    private var searchField: some View {
        HStack(spacing: LayoutTokens.sm) {
            Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Ink.muted).frame(width: 16)
            TextField("Search", text: $library.query, prompt: Text("Search").foregroundStyle(Ink.muted))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Ink.primary)
                .focused($searchFocused)
                .accessibilityLabel("Search conversations, memories and instructions")
                .onSubmit {
                    searchConversations(library.query)
                    Task { await library.searchMemory() }
                }
                .onKeyPress(.downArrow) { library.moveSelection(1, among: library.results); return .handled }
                .onKeyPress(.upArrow) { library.moveSelection(-1, among: library.results); return .handled }
                .onExitCommand { library.query = "" }
            Keycap("⌘K")
        }
        .padding(.horizontal, LayoutTokens.sm)
        .frame(height: 32)
        .background(Surface.raised, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(searchFocused ? RaphaelIdentity.accent.opacity(0.55) : Surface.hairline, lineWidth: 1)
        }
        .background {
            Button("Search") { searchFocused = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
        }
        .onAppear { searchFocused = true }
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
            .font(.system(size: 12))
            .foregroundStyle(Ink.muted)
            .padding(.horizontal, LayoutTokens.sm).padding(.top, LayoutTokens.xl).padding(.bottom, LayoutTokens.sm)
    }

    private func navRow(_ title: String, icon: String? = nil, dot: Color? = nil, count: Int? = nil, trailing: String? = nil,
                        selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: LayoutTokens.sm) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13)).foregroundStyle(Ink.muted).frame(width: 16)
                } else if let dot {
                    AgentDot(color: dot).frame(width: 16)
                }
                Text(title).lineLimit(1)
                Spacer(minLength: LayoutTokens.sm)
                if let count { Text("\(count)").font(.system(size: 12, design: .monospaced)).monospacedDigit().foregroundStyle(Ink.muted) }
                if let trailing { Text(trailing).font(.system(size: 12, design: .monospaced)).foregroundStyle(Ink.muted).lineLimit(1) }
            }
            .font(.system(size: 13))
            .foregroundStyle(Ink.primary)
            .padding(.horizontal, LayoutTokens.sm)
            .frame(height: 32)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8).fill(Surface.raised)
                        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.horizontal, 6) }
                }
            }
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
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Ink.secondary)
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
            .tint(Ink.muted)
            .disabled(library.isRefreshing)
        }
        .font(.system(size: 12))
        .foregroundStyle(Ink.muted)
        .padding(.horizontal, LayoutTokens.xl - 4).padding(.vertical, LayoutTokens.md)
        .background(Surface.deepest)
    }

    // MARK: Results

    private var resultColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            resultHeader
            if library.results.isEmpty { emptyResults } else { resultList }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Surface.window)
        .navigationTitle("")
    }

    private var resultHeading: String {
        let query = library.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = library.results.count
        if query.isEmpty { return library.projectFilter.map { "Recent in \(URL(fileURLWithPath: $0).lastPathComponent)" } ?? "Recently updated" }
        return "\(count) \(count == 1 ? "result" : "results") for \u{201C}\(query)\u{201D}"
    }

    private var resultHeader: some View {
        HStack(spacing: LayoutTokens.sm) {
            Text(resultHeading).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            Menu {
                Picker("Source", selection: $library.sourceFilter) {
                    Text("All sources").tag("All sources")
                    ForEach(library.sources, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "line.3.horizontal.decrease")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .tint(library.sourceFilter == "All sources" ? Ink.muted : Ink.primary)
            .help(library.sourceFilter == "All sources" ? "Filter by source" : "Showing \(library.sourceFilter)")
        }
        .font(.system(size: 13))
        .foregroundStyle(Ink.secondary)
        .padding(.horizontal, LayoutTokens.lg)
        .frame(height: 44)
        .overlay(alignment: .bottom) { Hairline() }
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
                .font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.primary)
            Text(library.query.isEmpty ? "Saved conversations appear here. Add a project for its memories and instructions." : "Try another word or a quoted phrase.")
                .font(.system(size: 13)).foregroundStyle(Ink.secondary)
            if library.query.isEmpty {
                Button("Add project…") { library.addRoot(mode: .agentFiles) }
                    .buttonStyle(RaphaelButtonStyle(role: .secondary)).padding(.top, LayoutTokens.sm)
            }
        }
        .padding(LayoutTokens.lg)
    }

    /// The selected conversation's preview knows which event matched; other rows show their path.
    private func shown(_ record: PersonalSearchRecord) -> PersonalSearchRecord {
        library.selectedPreview?.id == record.id ? library.selectedPreview! : record
    }

    private func resultRow(_ record: PersonalSearchRecord) -> some View {
        let selected = library.selectedID == record.id
        let detail = shown(record)
        return Button { library.selectedID = record.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(highlighted(record.title)).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.primary).lineLimit(2)
                if !record.excerpt.isEmpty {
                    Text(highlighted(record.excerpt)).font(.system(size: 13)).foregroundStyle(Ink.secondary).lineLimit(2)
                        .padding(.top, LayoutTokens.xs)
                }
                SourceLineLabel(text: detail.sourceLine, dot: dotColor(record)).padding(.top, LayoutTokens.sm)
            }
            .lineSpacing(3)
            .padding(.vertical, LayoutTokens.md).padding(.horizontal, LayoutTokens.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Surface.card : .clear)
            .overlay(alignment: .leading) {
                if selected { Rectangle().fill(RaphaelIdentity.accent).frame(width: 2) }
            }
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Copy with source") { copyContext(record) }.disabled(record.isMetadataOnly)
            Button("Reveal in Finder") { NSWorkspace.shared.selectFile(record.path, inFileViewerRootedAtPath: "") }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dotColor(_ record: PersonalSearchRecord) -> Color {
        RaphaelIdentity.agentColor(record.agentKey ?? "")
    }

    /// Matched words sit on the accent at 24%.
    private func highlighted(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        let terms = library.query.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 1 }
        for term in terms {
            var cursor = attributed.startIndex
            while cursor < attributed.endIndex, let range = attributed[cursor...].range(of: term, options: .caseInsensitive) {
                attributed[range].backgroundColor = Color(nsColor: RaphaelIdentity.matchNS)
                attributed[range].foregroundColor = Ink.primary
                cursor = range.upperBound
            }
        }
        return attributed
    }

    // MARK: Detail

    private var detail: some View {
        HStack(spacing: 0) {
            Group {
                if library.presentation == .graph { RaphaelGraphView(library: library) } else { conversationColumn }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if showsInspector, let record = library.selection {
                Rectangle().fill(Surface.hairline).frame(width: 1)
                RaphaelInspector(library: library, record: record)
                    .frame(width: Self.inspectorWidth)
            }
        }
        .background(Surface.window)
        .toolbar { detailToolbar }
    }

    @ToolbarContentBuilder
    private var detailToolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) { segments }
        ToolbarItemGroup(placement: .primaryAction) {
            if let record = library.selection {
                if record.sessionID != nil, !shareTargets.isEmpty {
                    shareMenu(record) { Label("Share with…", systemImage: "square.and.arrow.up") }
                }
                Button(library.contextCopied ? "Copied" : "Copy with source", systemImage: library.contextCopied ? "checkmark" : "doc.on.doc") {
                    copyContext(record)
                }
                .help("Copy this passage with its source")
                .disabled(library.isLoadingPreview || library.previewError != nil || record.isMetadataOnly)
            }
            Button(showsInspector ? "Hide connections" : "Show connections", systemImage: "sidebar.right") { showsInspector.toggle() }
                .help(showsInspector ? "Hide connections" : "Show connections")
        }
    }

    private var segments: some View {
        HStack(spacing: 0) {
            segment("Conversation", on: library.presentation != .graph) { library.presentation = .results }
            segment("Graph", on: library.presentation == .graph) { library.presentation = .graph }
        }
        .padding(2)
        .background(Surface.raised, in: RoundedRectangle(cornerRadius: 8))
    }

    private func segment(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(on ? Ink.primary : Ink.secondary)
                .padding(.horizontal, LayoutTokens.md)
                .frame(height: 24)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: Graphite.selectedSegment))
                            .overlay(alignment: .bottom) { Rectangle().fill(RaphaelIdentity.accent).frame(height: 2) }
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var conversationColumn: some View {
        if let record = library.selection {
            VStack(alignment: .leading, spacing: 0) {
                documentHeader(record)
                if record.kind == .conversation, !record.isMetadataOnly, let detail = conversationDetail(record) {
                    detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity).clipped()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: LayoutTokens.md) {
                            if library.isLoadingPreview { ProgressView("Reading conversation…").controlSize(.small) }
                            if let message = library.previewError { Text(message).foregroundStyle(Ink.secondary) }
                            Text(record.text).font(.system(size: 14.5)).foregroundStyle(Ink.primary).lineSpacing(7.5).textSelection(.enabled)
                            SourceLineLabel(text: shown(record).sourceLine, dot: nil)
                        }
                        .frame(maxWidth: Self.measure, alignment: .leading)
                        .padding(.horizontal, 40).padding(.bottom, LayoutTokens.xl)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                Text("Find your way back").font(.system(size: 20, weight: .medium)).foregroundStyle(Ink.primary)
                Text("Search for a word you remember, then pick a result to read the original and where it came from.")
                    .font(.system(size: 13)).foregroundStyle(Ink.secondary)
            }
            .frame(maxWidth: 360, alignment: .leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static let measure: CGFloat = 600

    private func documentHeader(_ record: PersonalSearchRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(record.title)
                .font(.system(size: 28, weight: .medium)).tracking(-0.28)
                .foregroundStyle(Ink.primary).lineLimit(3).textSelection(.enabled)
                .frame(maxWidth: Self.measure, alignment: .leading)
            HStack(spacing: LayoutTokens.sm) {
                AgentDot(color: dotColor(record))
                Text(metaLine(record))
            }
            .font(.system(size: 13)).foregroundStyle(Ink.secondary).lineLimit(1)
            .padding(.top, LayoutTokens.md)
            .help(record.citation)
            HStack(spacing: LayoutTokens.sm) { actions(record) }.padding(.top, LayoutTokens.lg + 4)
            if let status = library.shareStatus {
                Text(status).font(.system(size: 12)).foregroundStyle(Ink.muted).padding(.top, LayoutTokens.sm)
            }
        }
        .padding(.horizontal, 40).padding(.top, 32).padding(.bottom, LayoutTokens.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metaLine(_ record: PersonalSearchRecord) -> String {
        let when = record.modified.formatted(.relative(presentation: .named))
        let place = record.project.map { URL(fileURLWithPath: $0).lastPathComponent }
        var parts: [String]
        if record.kind == .conversation {
            parts = [place.map { "\(record.source) in \($0)" } ?? record.source, when]
        } else {
            parts = ["\(record.kind.rawValue) in \(record.source)", when]
        }
        if record.isMetadataOnly { parts.append("title only") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private func actions(_ record: PersonalSearchRecord) -> some View {
        if record.kind == .conversation {
            if canResume(record) {
                Button("Resume in Terminal") { resume(record) }
                    .buttonStyle(RaphaelButtonStyle(role: .primary)).help("Resume this session in its original CLI")
            }
            if record.sessionID != nil, let target = shareTarget(for: record) {
                Button("Share with \(target.name)") { share(record, target) }
                    .buttonStyle(RaphaelButtonStyle(role: .secondary))
                    .help("Copy a prompt that names this session, then open \(target.name). It reads the session through Raphael.")
            }
        } else {
            Button(library.contextCopied ? "Copied" : "Copy with source") { copyContext(record) }
                .buttonStyle(RaphaelButtonStyle(role: .primary))
            Button("Reveal in Finder") { NSWorkspace.shared.selectFile(record.path, inFileViewerRootedAtPath: "") }
                .buttonStyle(RaphaelButtonStyle(role: .secondary))
        }
    }

    /// The other agent: a Codex session goes to Claude Code and the other way round.
    private func shareTarget(for record: PersonalSearchRecord) -> SessionShare.Target? {
        shareTargets.first { $0.rawValue != record.agentKey } ?? shareTargets.first
    }

    private func copyContext(_ record: PersonalSearchRecord) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(shown(record).contextPacket, forType: .string)
        library.contextCopied = true
    }

    private func shareMenu(_ record: PersonalSearchRecord, @ViewBuilder label: () -> some View) -> some View {
        Menu {
            Section("Hand this session to") {
                ForEach(shareTargets) { target in Button(target.name) { share(record, target) } }
            }
        } label: { label() }
            .help("Copy a prompt that names this session, then open the agent. It reads the session through Raphael.")
    }

    private var sourceSheet: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.lg) {
            Text("Your sources").font(.system(size: 20, weight: .medium))
            Text("Raphael reads saved conversations and context files from this Mac. No provider sign-in or AI request is needed. Add a project or notes folder; originals stay unchanged.")
                .font(.callout).foregroundStyle(Ink.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutTokens.md) {
                    if let notice = library.conversationNotice {
                        Label(notice, systemImage: "info.circle").font(.callout).foregroundStyle(Ink.secondary)
                    }
                    Text("Saved conversations on this Mac").font(.system(size: 12)).foregroundStyle(Ink.muted)
                    ForEach(library.conversationSources) { source in
                        HStack(alignment: .top, spacing: LayoutTokens.sm) {
                            AgentDot(color: source.enabled ? RaphaelIdentity.agentColor(source.id) : Ink.muted).padding(.top, 5)
                            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                Text(source.name).font(.system(size: 13, weight: .medium))
                                Text(!source.enabled ? "Disabled in Settings → Agents" : source.count == 0 ? "No saved history found" : "\(source.searchableCount) transcripts · \(source.metadataOnlyCount) title-only records")
                                    .font(.caption).foregroundStyle(Ink.secondary)
                            }
                            Spacer()
                        }
                    }
                    DisclosureGroup("About Cursor CLI coverage") {
                        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                            Text("Cursor CLI transcripts and supported ACP sessions are searchable. Older chat databases may supply only a title and location; those results are labelled Title only.")
                            Text("For project context, add the project folder: Raphael reads AGENTS.md, CLAUDE.md, and .cursor/rules. Cursor User Rules and cloud memories are not imported automatically.")
                        }.font(.callout).foregroundStyle(Ink.secondary).padding(.top, LayoutTokens.sm)
                    }
                    Hairline()
                    Text("Memories, instructions and notes").font(.system(size: 12)).foregroundStyle(Ink.muted)
                    if library.roots.isEmpty { Text("Add a project to include its memory and rules files.").font(.callout).foregroundStyle(Ink.secondary) }
                    ForEach(library.roots) { root in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                Text(root.name).font(.system(size: 13, weight: .medium))
                                Text(root.path).font(.caption.monospaced()).foregroundStyle(Ink.secondary).textSelection(.enabled)
                                Text(root.mode == .notes ? "Markdown and text notes" : "Memory files and project instructions, including Cursor rules").font(.caption).foregroundStyle(Ink.muted)
                            }
                            Spacer()
                            Button("Remove") { library.removeRoot(root) }.disabled(library.isRefreshing)
                                .buttonStyle(RaphaelButtonStyle(role: .secondary))
                        }
                        Hairline()
                    }
                    ForEach(Array(library.report.warnings.enumerated()), id: \.offset) { _, warning in
                        Label(warning, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(Ink.secondary)
                    }
                    Hairline()
                    Toggle("Include agent sub-sessions", isOn: $library.includeSubagents)
                        .help("Include internal reviews and background agent conversations in search results.")
                }
            }
            HStack(spacing: LayoutTokens.sm) {
                Button("Add project…") { library.addRoot(mode: .agentFiles) }.disabled(library.isRefreshing)
                    .buttonStyle(RaphaelButtonStyle(role: .secondary))
                Button("Add notes…") { library.addRoot(mode: .notes) }.disabled(library.isRefreshing)
                    .buttonStyle(RaphaelButtonStyle(role: .secondary))
                Spacer()
                Button("Done") { library.showSources = false }.keyboardShortcut(.defaultAction)
                    .buttonStyle(RaphaelButtonStyle(role: .primary))
            }
        }
        .padding(LayoutTokens.xl).frame(width: 680, height: 600)
        .foregroundStyle(Ink.primary)
        .background(Surface.window)
    }
}

extension PersonalSearchRecord {
    /// `codex`, `claude`, … for conversations; nil for files.
    var agentKey: String? {
        guard kind == .conversation else { return nil }
        let parts = id.split(separator: ":")
        if parts.count >= 3, parts[0] == "session" { return String(parts[1]) }
        return source.split(separator: " ").first.map { $0.lowercased() }
    }

    var sourceLine: String {
        SourceLine.text(path: path, agent: agentKey, project: project,
                        line: line ?? SourceLine.line(eventID: eventID, agent: agentKey))
    }

    func belongs(toProject folder: String) -> Bool {
        project == folder || path.hasPrefix(folder + "/")
    }
}

/// A 6-point agent dot. Agent colours appear only here and in the graph.
struct AgentDot: View {
    let color: Color
    var body: some View { Circle().fill(color).frame(width: 6, height: 6) }
}

/// The signature: a muted mono line naming where a record came from.
struct SourceLineLabel: View {
    let text: String
    let dot: Color?
    var body: some View {
        HStack(spacing: LayoutTokens.sm) {
            if let dot { AgentDot(color: dot) }
            Text(text).lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 11.5, design: .monospaced))
        .foregroundStyle(Ink.muted)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Surface.hairline).frame(height: 1) }
}

struct Keycap: View {
    let label: String
    init(_ label: String) { self.label = label }
    var body: some View {
        Text(label)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Ink.muted)
            .padding(.horizontal, LayoutTokens.xs)
            .frame(height: 16)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Surface.hairline, lineWidth: 1))
    }
}

/// Primary: off-white with dark text. Secondary: raised graphite with a hairline.
struct RaphaelButtonStyle: ButtonStyle {
    enum Role { case primary, secondary }
    let role: Role
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(role == .primary ? Surface.window : Ink.primary)
            .padding(.horizontal, LayoutTokens.lg)
            .frame(height: 32)
            .background(role == .primary ? Ink.primary : Surface.raised, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if role == .secondary { RoundedRectangle(cornerRadius: 8).strokeBorder(Surface.hairline, lineWidth: 1) }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
                    if let error = library.error { Text(error).font(.caption).foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, minHeight: 130, alignment: .leading).padding(LayoutTokens.lg)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(library.query.isEmpty ? "Recently updated" : "Matches")
                            .font(.system(size: 12)).foregroundStyle(Ink.muted)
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
                                .background(library.selectedID == record.id ? Surface.raised : Color.clear,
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
