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
    enum Presentation: String, CaseIterable { case results = "Results", map = "Map", timeline = "Timeline" }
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
    var previewRequestID = UUID()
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
        guard !isRefreshing else { return }
        addNewGrokDefaults()
        isRefreshing = true
        error = nil
        defer { isRefreshing = false }
        do {
            if engine == nil { engine = try PersonalMemoryIndex(url: indexURL) }
            if let engine { report = try await engine.refresh(roots: roots) }
            await searchMemory()
        } catch is CancellationError { return }
        catch { self.error = error.localizedDescription }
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
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            HSplitView {
                sidebar.frame(minWidth: 175, idealWidth: 190, maxWidth: 240)
                workspace.frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                inspector.frame(minWidth: 300, idealWidth: 380, maxWidth: 560)
            }
            Divider()
            statusBar
        }
        .background(Surface.chrome)
        .frame(minWidth: 920, minHeight: 600)
        .task { searchFocused = true; await library.refresh() }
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

    private var searchBar: some View {
        HStack(spacing: LayoutTokens.lg) {
            Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
            TextField("Search your conversations, memories, and instructions", text: $library.query)
                .font(.title3).textFieldStyle(.plain).focused($searchFocused)
                .accessibilityLabel("Search personal archive")
                .onSubmit {
                    searchConversations(library.query)
                    Task { await library.searchMemory() }
                }
            if !library.query.isEmpty {
                Button { library.query = ""; library.selectedID = nil; library.selectedPreview = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).help("Clear search")
            }
            Button { library.showSources = true } label: { Label("Sources", systemImage: "externaldrive") }
            Button {
                searchConversations(library.query)
                Task { await library.refresh() }
            } label: { Image(systemName: "arrow.clockwise") }
                .disabled(library.isRefreshing).help("Refresh memory files")
        }
        .padding(LayoutTokens.lg)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.lg) {
            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                Text("LIBRARY").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("Your context").font(.title2.weight(.semibold))
                Text("\(library.sessionCount) \(library.sessionCount == 1 ? "conversation" : "conversations")\n\(library.report.files) context files")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(PersonalSearchLibrary.Scope.allCases, id: \.self) { scope in
                Button {
                    library.selectScope(scope)
                } label: {
                    HStack(spacing: LayoutTokens.sm) {
                        Image(systemName: scopeIcon(scope)).frame(width: 18)
                        Text(scope.rawValue)
                        Spacer(minLength: 0)
                    }
                    .padding(LayoutTokens.sm)
                    .background(library.scope == scope ? RaphaelIdentity.accent.opacity(0.13) : Color.clear,
                                in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Divider()
            Text("FILTER BY SOURCE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Picker("Source", selection: $library.sourceFilter) {
                Text("All sources").tag("All sources")
                ForEach(library.sources, id: \.self) { Text($0).tag($0) }
            }.labelsHidden()
            Spacer()
            Text("Add a project to include its memory and rules, including Cursor CLI instructions.").font(.caption).foregroundStyle(.secondary)
            Button("Add project…", systemImage: "folder.badge.plus") { library.addRoot(mode: .agentFiles) }.disabled(library.isRefreshing)
            Button("Add notes…") { library.addRoot(mode: .notes) }.disabled(library.isRefreshing)
        }
        .padding(LayoutTokens.md)
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            HStack {
                Text(library.query.isEmpty ? "Recently updated" : "\(library.results.count) \(library.results.count == 1 ? "result" : "results")").font(.headline)
                Spacer()
                Picker("Display", selection: $library.presentation) {
                    ForEach(PersonalSearchLibrary.Presentation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 235)
            }.padding(LayoutTokens.md)
            Divider()
            if library.results.isEmpty {
                ContentUnavailableView {
                    Label(library.isRefreshing || library.isSearchingConversations ? "Searching your archive" : library.query.isEmpty ? "Build your library" : "No results", systemImage: "magnifyingglass")
                } description: {
                    Text(library.query.isEmpty ? "Your saved conversations appear here. Add a project to include its memories and instructions, or add a folder of notes." : "Try another word or a quoted phrase. Check the type and source filters, or open Sources to see what's available.")
                }
            } else if library.presentation == .map {
                PersonalEvidenceMap(records: Array(library.results.prefix(24)), selectedID: $library.selectedID)
            } else {
                List(selection: $library.selectedID) {
                    ForEach(library.results) { record in
                        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                            HStack {
                                kindLabel(record)
                                if record.isMetadataOnly { Text("Title only").font(.caption2).foregroundStyle(.secondary) }
                                Spacer()
                                Text(record.modified, style: .date).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text(record.title).font(.headline).lineLimit(2)
                            Text(record.excerpt).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                            Text(record.source).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, LayoutTokens.sm)
                        .tag(record.id)
                    }
                }.listStyle(.inset)
            }
        }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let record = library.selection {
                VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                    kindLabel(record)
                    Text(record.title).font(.title3.weight(.semibold)).lineLimit(3).textSelection(.enabled)
                    Text(record.citation).font(.caption.monospaced()).foregroundStyle(.secondary)
                        .textSelection(.enabled).lineLimit(4)
                    Text(record.isMetadataOnly ? "Message transcript unavailable" : "Original source · \(record.source)").font(.caption).foregroundStyle(.secondary)
                }.padding(LayoutTokens.lg)
                Divider()
                if record.kind == .conversation,
                   !record.isMetadataOnly, let detail = conversationDetail(record) {
                    detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                        .clipped().background(Surface.paper)
                } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: LayoutTokens.md) {
                        if library.isLoadingPreview { ProgressView("Reading conversation…") }
                        if let message = library.previewError { Text(message).foregroundStyle(.orange) }
                        Text(record.text).font(.callout).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(LayoutTokens.lg)
                }.background(Surface.paper)
                }
                Divider()
                HStack {
                    Button(library.contextCopied ? "Copied with source" : "Copy with source", systemImage: library.contextCopied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(record.contextPacket, forType: .string)
                        library.contextCopied = true
                    }.disabled(library.isLoadingPreview || library.previewError != nil || record.isMetadataOnly)
                    Spacer()
                    Button("Reveal file") { NSWorkspace.shared.selectFile(record.path, inFileViewerRootedAtPath: "") }
                }.padding(LayoutTokens.md)
            } else {
                VStack(alignment: .leading, spacing: LayoutTokens.lg) {
                    Image(systemName: "doc.text.magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Find your way back").font(.title2.weight(.semibold))
                    Text("Search a word you remember, then select a result to read the original.").foregroundStyle(.secondary)
                    Divider()
                    Label("Conversations are discovered from supported tools.", systemImage: "bubble.left.and.bubble.right")
                    Label("Add a project for its memories and instructions.", systemImage: "folder")
                    Label("Copy a passage with its source for your next task.", systemImage: "doc.on.doc")
                    Button("See available sources") { library.showSources = true }
                }.font(.callout).padding(LayoutTokens.xl).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }.frame(maxHeight: .infinity)
    }

    private var statusBar: some View {
        HStack(spacing: LayoutTokens.sm) {
            if library.isRefreshing || library.isSearchingConversations || library.isSearchingMemories {
                ProgressView().controlSize(.small)
                Text(library.isRefreshing ? "Indexing memory files…" : "Searching…")
            } else {
                Image(systemName: "internaldrive").foregroundStyle(.secondary)
                Text("Search stays on this Mac")
            }
            Spacer()
            if let error = library.error {
                Text(error).foregroundStyle(.red).lineLimit(1).help(error)
            } else if !library.report.warnings.isEmpty {
                Button("\(library.report.warnings.count) source notices") { library.showSources = true }.buttonStyle(.link)
            } else if library.conversationNotice != nil {
                Button("Conversation index notice") { library.showSources = true }.buttonStyle(.link)
            } else {
                Button("\(library.report.files) context files · Sources") { library.showSources = true }.buttonStyle(.link)
            }
        }.font(.caption).padding(.horizontal, LayoutTokens.md).padding(.vertical, LayoutTokens.sm)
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

    private func kindLabel(_ record: PersonalSearchRecord) -> some View {
        Label(record.kind.rawValue, systemImage: record.kind == .conversation ? "bubble.left.and.bubble.right" : record.kind == .instruction ? "list.bullet.rectangle" : "book.closed")
            .font(.caption.weight(.medium)).foregroundStyle(personalSourceColor(record.kind))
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

private func personalSourceColor(_ kind: PersonalSourceKind) -> Color {
    switch kind { case .memory: return .teal; case .instruction: return .orange; case .conversation: return .blue }
}

/// Every edge means only "belongs to this source". No inferred semantic links.
private struct PersonalEvidenceMap: View {
    let records: [PersonalSearchRecord]
    @Binding var selectedID: String?
    private var groups: [String] { Array(Set(records.map(\.source))).sorted() }
    private var ordered: [PersonalSearchRecord] { groups.flatMap { source in records.filter { $0.source == source } } }
    private func y(_ index: Int) -> CGFloat { CGFloat(index) * 86 + 54 }
    private func groupY(_ source: String) -> CGFloat {
        let indices = ordered.indices.filter { ordered[$0].source == source }
        return indices.map { y($0) }.reduce(0, +) / CGFloat(max(1, indices.count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
            Text("Sources → matching passages").font(.caption.weight(.semibold))
            Text("Connections show source membership. Showing up to 24 matches.").font(.caption).foregroundStyle(.secondary)
            ScrollView {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            for (index, record) in ordered.enumerated() {
                                var path = Path()
                                path.move(to: CGPoint(x: 100, y: groupY(record.source)))
                                path.addCurve(to: CGPoint(x: width * 0.39, y: y(index)),
                                    control1: CGPoint(x: width * 0.32, y: groupY(record.source)),
                                    control2: CGPoint(x: width * 0.28, y: y(index)))
                                context.stroke(path, with: .color(personalSourceColor(record.kind).opacity(0.35)), lineWidth: 1)
                            }
                        }
                        ForEach(groups, id: \.self) { source in
                            Text(source).font(.caption.weight(.medium)).multilineTextAlignment(.center)
                                .frame(width: 96).padding(.vertical, LayoutTokens.sm)
                                .background(Surface.chrome, in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                                .overlay(RoundedRectangle(cornerRadius: LayoutTokens.sm).stroke(Surface.hairline))
                                .position(x: 50, y: groupY(source))
                        }
                        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, record in
                            Button { selectedID = record.id } label: {
                                VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                    Text(record.kind.rawValue).font(.caption2).foregroundStyle(personalSourceColor(record.kind))
                                    Text(record.title).font(.callout.weight(.medium)).lineLimit(2)
                                }
                                .frame(width: max(100, width * 0.55), height: 58, alignment: .leading)
                                .padding(LayoutTokens.sm)
                                .background(selectedID == record.id ? RaphaelIdentity.accent.opacity(0.14) : Surface.paper,
                                    in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                                .overlay(RoundedRectangle(cornerRadius: LayoutTokens.sm).stroke(selectedID == record.id ? RaphaelIdentity.accent : Surface.hairline))
                            }.buttonStyle(.plain).position(x: width * 0.69, y: y(index))
                        }
                    }
                }.frame(height: CGFloat(records.count) * 86 + 20)
            }
        }.padding(LayoutTokens.md)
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
