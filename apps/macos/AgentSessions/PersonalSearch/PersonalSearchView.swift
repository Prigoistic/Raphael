import SwiftUI
import AppKit
import Combine

@MainActor
final class PersonalSearchLibrary: ObservableObject {
    enum Scope: String, CaseIterable { case all = "Everything", conversations = "Conversations", memories = "Memories", instructions = "Instructions" }
    enum Presentation: String, CaseIterable { case results = "Results", map = "Map", timeline = "Timeline" }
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
    @Published var selectedPreview: PersonalSearchRecord?
    @Published var sessionCount = 0
    @Published var showSources = false
    @Published var contextCopied = false
    var previewRequestID = UUID()
    private var engine: PersonalMemoryIndex?
    private let indexURL: URL
    private let defaults: UserDefaults
    private let rootsKey = "PersonalSearch.SourceRoots.v1"

    init(indexURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.indexURL = indexURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Raphael/memories.sqlite")
        if let data = defaults.data(forKey: rootsKey), let saved = try? JSONDecoder().decode([PersonalSearchRoot].self, from: data) {
            roots = saved
        } else {
            roots = PersonalSearchRoot.defaults().filter { FileManager.default.fileExists(atPath: $0.path) }
        }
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
        if presentation == .timeline { return filtered.sorted { $0.modified > $1.modified } }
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

    func refresh() async {
        guard !isRefreshing else { return }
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
            : "Index agent memory and instruction files in this project. Code and conversation logs are excluded."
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
    var openConversation: (PersonalSearchRecord) -> Void = { _ in }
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
                Button { library.query = "" } label: { Image(systemName: "xmark.circle.fill") }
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
                Text("RAPHAEL").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("Your archive").font(.title2.weight(.semibold))
                Text("Conversations: \(library.sessionCount)\nMemory / instruction files: \(library.report.files)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(PersonalSearchLibrary.Scope.allCases, id: \.self) { scope in
                Button {
                    library.scope = scope
                } label: {
                    HStack(spacing: LayoutTokens.sm) {
                        Image(systemName: scopeIcon(scope)).frame(width: 18)
                        Text(scope.rawValue)
                        Spacer(minLength: 0)
                    }
                    .padding(LayoutTokens.sm)
                    .background(library.scope == scope ? Color.accentColor.opacity(0.13) : Color.clear,
                                in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Divider()
            Picker("Source", selection: $library.sourceFilter) {
                Text("All sources").tag("All sources")
                ForEach(library.sources, id: \.self) { Text($0).tag($0) }
            }.labelsHidden()
            Spacer()
            Text("Original sources, linked together.").font(.caption).foregroundStyle(.secondary)
            Button("Add project…") { library.addRoot(mode: .agentFiles) }.disabled(library.isRefreshing)
            Button("Add notes…") { library.addRoot(mode: .notes) }.disabled(library.isRefreshing)
        }
        .padding(LayoutTokens.md)
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            HStack {
                Text(library.query.isEmpty ? "Recent sources" : "\(library.results.count) matches").font(.headline)
                Spacer()
                Picker("Display", selection: $library.presentation) {
                    ForEach(PersonalSearchLibrary.Presentation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 235)
            }.padding(LayoutTokens.md)
            Divider()
            if library.results.isEmpty {
                ContentUnavailableView {
                    Label(library.isRefreshing || library.isSearchingConversations ? "Searching your archive" : "No matching sources", systemImage: "magnifyingglass")
                } description: {
                    Text("Try a distinctive word, a file name, or a quoted phrase. Add a project to include its memory and instruction files.")
                }
            } else if library.presentation == .map {
                PersonalEvidenceMap(records: Array(library.results.prefix(24)), selectedID: $library.selectedID)
            } else {
                List(selection: $library.selectedID) {
                    ForEach(library.results) { record in
                        VStack(alignment: .leading, spacing: LayoutTokens.sm) {
                            HStack {
                                kindLabel(record)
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
                    Text(record.title).font(.title3.weight(.semibold)).textSelection(.enabled)
                    Text(record.citation).font(.caption.monospaced()).foregroundStyle(.secondary)
                        .textSelection(.enabled).lineLimit(4)
                    Text("Recorded source · verify current applicability").font(.caption).foregroundStyle(.secondary)
                }.padding(LayoutTokens.lg)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: LayoutTokens.md) {
                        if library.isLoadingPreview { ProgressView("Reading conversation…") }
                        if let message = library.previewError { Text(message).foregroundStyle(.orange) }
                        Text(record.text).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(LayoutTokens.lg)
                }.background(Surface.paper)
                Divider()
                HStack {
                    Button(library.contextCopied ? "Copied" : "Copy context", systemImage: library.contextCopied ? "checkmark" : "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(record.contextPacket, forType: .string)
                        library.contextCopied = true
                    }.disabled(library.isLoadingPreview || library.previewError != nil)
                    Spacer()
                    if record.kind == .conversation {
                        Button("Open transcript") { openConversation(record) }
                    } else {
                        Button("Reveal file") { NSWorkspace.shared.selectFile(record.path, inFileViewerRootedAtPath: "") }
                    }
                }.padding(LayoutTokens.md)
            } else {
                ContentUnavailableView("Follow the evidence", systemImage: "doc.text.magnifyingglass",
                    description: Text("Select a passage or conversation to inspect its original source and copy a cited context packet."))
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
                Text("Local keyword search · original source evidence")
            }
            Spacer()
            if let error = library.error {
                Text(error).foregroundStyle(.red).lineLimit(1).help(error)
            } else if !library.report.warnings.isEmpty {
                Button("\(library.report.warnings.count) source notices") { library.showSources = true }.buttonStyle(.link)
            } else {
                Text("\(library.report.skipped) files unchanged").foregroundStyle(.secondary)
            }
        }.font(.caption).padding(.horizontal, LayoutTokens.md).padding(.vertical, LayoutTokens.sm)
    }

    private var sourceSheet: some View {
        VStack(alignment: .leading, spacing: LayoutTokens.lg) {
            Text("Sources on this Mac").font(.title2.weight(.semibold))
            Text("Conversations use Agent Sessions’ enabled providers. Memory sources below are read-only. Removing a source clears its derived search index.")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutTokens.md) {
                    ForEach(library.roots) { root in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: LayoutTokens.xs) {
                                Text(root.name).font(.headline)
                                Text(root.path).font(.caption.monospaced()).textSelection(.enabled)
                                Text(root.mode == .notes ? "Markdown and text notes" : "Agent instructions and memory files").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Remove") { library.removeRoot(root) }.disabled(library.isRefreshing)
                        }
                        Divider()
                    }
                    ForEach(Array(library.report.warnings.enumerated()), id: \.offset) { _, warning in
                        Label(warning, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            HStack {
                Button("Add project…") { library.addRoot(mode: .agentFiles) }
                Button("Add notes…") { library.addRoot(mode: .notes) }
                Spacer()
                Button("Done") { library.showSources = false }.keyboardShortcut(.defaultAction)
            }.disabled(library.isRefreshing)
        }.padding(LayoutTokens.xl).frame(width: 620, height: 500)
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
                                .background(selectedID == record.id ? Color.accentColor.opacity(0.14) : Surface.paper,
                                    in: RoundedRectangle(cornerRadius: LayoutTokens.sm))
                                .overlay(RoundedRectangle(cornerRadius: LayoutTokens.sm).stroke(selectedID == record.id ? Color.accentColor : Surface.hairline))
                            }.buttonStyle(.plain).position(x: width * 0.69, y: y(index))
                        }
                    }
                }.frame(height: CGFloat(records.count) * 86 + 20)
            }
        }.padding(LayoutTokens.md)
    }
}
