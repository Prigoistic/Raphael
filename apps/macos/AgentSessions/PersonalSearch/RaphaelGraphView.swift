import SwiftUI
import AppKit

/// The sinopia drawing: vermilion underdrawing lines, ink-outlined nodes, italic labels.
struct RaphaelGraphStyle {
    var edge = RaphaelIdentity.accent.opacity(0.55)
    var edgeFocus = RaphaelIdentity.accent
    var dimmed = 0.12
    var selection = RaphaelIdentity.accent
    var outline = Surface.ink
    var label = Surface.ink
    var nodeRadius: CGFloat = 3.5
    var radiusPerLink: CGFloat = 1.4
    var edgeWidth: CGFloat = 1.1
    var bend: CGFloat = 0.08
    var labelScale: CGFloat = 1.5
    var hubLabelScale: CGFloat = 0.35
    var hubMinimumLinks = 3
    var zoomRange: ClosedRange<CGFloat> = 0.1...6

    func labelFont(_ size: CGFloat, emphasised: Bool) -> Font {
        RaphaelType.font(size, emphasised ? .medium : .italic)
    }

    func color(_ node: RaphaelGraph.Node) -> Color {
        switch node.kind {
        case .project: Surface.list
        case .memory: Color(nsColor: RaphaelPalette.bone)
        case .instruction: RaphaelIdentity.gold
        case .file: Surface.inkSoft
        case .session: agentColor(node.agent ?? "")
        }
    }

    func outlineWidth(_ kind: RaphaelGraph.NodeKind) -> CGFloat {
        kind == .project ? 2.2 : 1
    }

    func agentColor(_ agent: String) -> Color {
        RaphaelIdentity.agentColor(agent)
    }

    func agentName(_ agent: String) -> String {
        ["claude": "Claude", "codex": "Codex", "cursor": "Cursor", "opencode": "OpenCode"][agent] ?? agent.capitalized
    }

    func radius(degree: Int, kind: RaphaelGraph.NodeKind) -> CGFloat {
        nodeRadius * (kind == .file ? 0.7 : 1) + radiusPerLink * CGFloat(degree).squareRoot()
    }

    /// A slightly bowed line, as if pulled by hand, drawn up to `progress`.
    func edgePath(from a: CGPoint, to b: CGPoint, progress: CGFloat = 1) -> Path {
        var path = Path()
        path.move(to: a)
        path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2 + (a.y - b.y) * bend,
                                                  y: (a.y + b.y) / 2 + (b.x - a.x) * bend))
        return progress < 1 ? path.trimmedPath(from: 0, to: progress) : path
    }

    /// Files are small squares; everything else is a circle.
    func nodePath(_ kind: RaphaelGraph.NodeKind, at point: CGPoint, radius: CGFloat) -> Path {
        let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
        return kind == .file ? Path(rect) : Path(ellipseIn: rect)
    }

    func ring(at point: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
    }
}

private struct RaphaelGraphStoreKey: EnvironmentKey {
    static let defaultValue = RaphaelGraphStore.standard
}

extension EnvironmentValues {
    var raphaelGraphStore: RaphaelGraphStore {
        get { self[RaphaelGraphStoreKey.self] }
        set { self[RaphaelGraphStoreKey.self] = newValue }
    }
}

struct RaphaelGraphFacts: Sendable {
    var graph = RaphaelGraph()
    var sessions: [String: RaphaelGraph.Session] = [:]
    var documents: [String: RaphaelGraph.Document] = [:]

    static func load(_ store: RaphaelGraphStore, includeFiles: Bool) throws -> RaphaelGraphFacts {
        let sessions = try store.loadSessions()
        let documents = try store.loadDocuments()
        let touched = includeFiles ? try store.loadTouched() : [:]
        return RaphaelGraphFacts(
            graph: RaphaelGraph(sessions: sessions, documents: documents, touched: touched, home: NSHomeDirectory()),
            sessions: Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }),
            documents: Dictionary(documents.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a }))
    }

    /// The record a graph node opens, when it is a session or an indexed file.
    func record(for node: RaphaelGraph.Node, source: (String) -> String) -> PersonalSearchRecord? {
        switch node.kind {
        case .session:
            guard let id = node.id.split(separator: ":", maxSplits: 1).last.map(String.init),
                  let session = sessions[id] else { return nil }
            var record = PersonalSearchRecord(id: "session:\(session.agent):\(session.id)", kind: .conversation,
                title: session.title, source: source(session.agent), path: session.path, line: nil, endLine: nil,
                modified: session.lastActivity ?? .distantPast, excerpt: session.repo ?? session.cwd ?? "",
                text: "Select this conversation to read its messages and tool activity here.")
            record.sessionID = session.id
            return record
        case .memory, .instruction:
            guard let path = node.path, let document = documents[path] else { return nil }
            let modified = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? .distantPast
            return PersonalSearchRecord(id: "memory:\(path):\(document.firstLine)",
                kind: document.kind == .instruction ? .instruction : .memory, title: document.title,
                source: document.source, path: path, line: document.firstLine, endLine: document.lastLine,
                modified: modified, excerpt: String(document.text.prefix(240)), text: document.text)
        case .project, .file:
            return nil
        }
    }
}

extension PersonalSearchRecord {
    var graphNodeID: String {
        if let sessionID { return RaphaelGraph.sessionID(sessionID) }
        return RaphaelGraph.documentID(path)
    }
}

extension PersonalSearchLibrary {
    /// Selects a graph node's record in the shared list and inspector; projects and files open nothing.
    func open(_ node: RaphaelGraph.Node, facts: RaphaelGraphFacts, style: RaphaelGraphStyle) -> Bool {
        if let record = results.first(where: { $0.graphNodeID == node.id }) {
            selectedID = record.id
        } else if let record = facts.record(for: node, source: { agent in
            conversations.first { $0.id.hasPrefix("session:\(agent):") }?.source ?? style.agentName(agent)
        }) {
            reveal(record)
        } else {
            return false
        }
        return true
    }
}

/// Recorded relationships among the current results (local) or the whole index (global).
struct RaphaelGraphView: View {
    enum Reach: String, CaseIterable { case local = "Local", global = "Global" }

    @ObservedObject var library: PersonalSearchLibrary
    var style = RaphaelGraphStyle()
    @Environment(\.raphaelGraphStore) private var store
    @StateObject private var simulation = RaphaelGraphSimulation()
    @State private var facts: RaphaelGraphFacts?
    @State private var loadError: String?
    @State private var reach = Reach.local
    @State private var includeFiles = false
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var cameraMoved = false
    @State private var size: CGSize = .zero
    @State private var hovered: Int?
    @State private var pointer: CGPoint?
    @State private var drag: Drag?
    @State private var scrollMonitor: Any?

    private enum Drag { case node(Int), pan(CGSize) }

    private var seeds: Set<String> {
        Set(library.results.map(\.graphNodeID))
    }

    private var displayKey: String {
        "\(reach.rawValue)|\(facts?.graph.nodes.count ?? -1)|\(facts?.graph.edges.count ?? -1)|\(seeds.sorted().joined(separator: ","))"
    }

    private var selectedIndex: Int? {
        library.selection.map(\.graphNodeID).flatMap(simulation.index(of:))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Surface.paper
                if simulation.graph.nodes.isEmpty {
                    VStack(spacing: LayoutTokens.sm) {
                        Text(facts == nil ? "Reading relationships" : "No recorded relationships")
                            .font(RaphaelType.font(20, .medium)).foregroundStyle(Surface.ink)
                        if let loadError { Text(loadError).font(RaphaelType.font(14, .italic)).foregroundStyle(Surface.inkSoft) }
                    }
                } else {
                    GraphCanvas(scale: scale, offset: offset, graph: simulation.graph, positions: simulation.positions,
                                focus: focus, hovered: hovered ?? dragged, selected: selectedIndex, style: style)
                        .contentShape(Rectangle())
                        .gesture(dragGesture)
                        .onTapGesture(coordinateSpace: .local) { select(at: $0) }
                        .gesture(MagnifyGesture().onChanged { value in
                            zoom(by: value.magnification / lastMagnification, around: value.startLocation)
                            lastMagnification = value.magnification
                        }.onEnded { _ in lastMagnification = 1 })
                        .onContinuousHover(coordinateSpace: .local) { phase in
                            switch phase {
                            case .active(let location):
                                pointer = location
                                if drag == nil { hovered = hit(location) }
                            case .ended:
                                pointer = nil
                                hovered = nil
                            }
                        }
                }
            }
            .overlay(alignment: .topLeading) { legend.padding(LayoutTokens.md) }
            .overlay(alignment: .bottomTrailing) { controls.padding(LayoutTokens.md) }
            .onAppear { size = geometry.size }
            .onChange(of: geometry.size) { _, new in size = new }
        }
        .task(id: "\(library.sessionCount)|\(library.report.files)|\(includeFiles)") { await load() }
        .onChange(of: displayKey, initial: true) { _, _ in show() }
        .onChange(of: simulation.isRunning) { _, running in
            if !running && !cameraMoved { withAnimation(.spring(duration: 0.6)) { fit() } }
        }
        .onAppear(perform: installScrollMonitor)
        .onDisappear {
            simulation.stop()
            if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
            scrollMonitor = nil
        }
    }

    @State private var lastMagnification: CGFloat = 1

    private var dragged: Int? {
        if case .node(let index) = drag { return index }
        return nil
    }

    private var focus: Set<Int>? {
        guard let center = hovered ?? dragged, simulation.graph.nodes.indices.contains(center) else { return nil }
        let id = simulation.graph.nodes[center].id
        return Set(simulation.graph.neighbours(of: id).compactMap { simulation.index(of: $0.node.id) } + [center])
    }

    private var legend: some View {
        let nodes = simulation.graph.nodes
        let agents = Set(nodes.compactMap(\.agent)).sorted()
        let kinds = RaphaelGraph.NodeKind.allCases.filter { kind in kind != .session && nodes.contains { $0.kind == kind } }
        return HStack(spacing: LayoutTokens.md) {
            ForEach(agents, id: \.self) { agent in key(style.agentColor(agent), style.agentName(agent)) }
            ForEach(kinds, id: \.self) { kind in
                key(style.color(RaphaelGraph.Node(id: "", kind: kind, title: "", agent: nil, path: nil)), kind.rawValue.capitalized)
            }
        }
        .font(RaphaelType.font(12.5, .italic))
        .foregroundStyle(Surface.inkSoft)
        .padding(.horizontal, LayoutTokens.md)
        .padding(.vertical, LayoutTokens.xs + 2)
        .background(Surface.paper, in: Capsule())
        .overlay(Capsule().strokeBorder(Surface.hairline, lineWidth: 1))
        .opacity(nodes.isEmpty ? 0 : 1)
    }

    private func key(_ color: Color, _ name: String) -> some View {
        HStack(spacing: LayoutTokens.xs) {
            Circle().fill(color).overlay(Circle().strokeBorder(style.outline, lineWidth: 0.75)).frame(width: 8, height: 8)
            Text(name)
        }
    }

    private var controls: some View {
        HStack(spacing: LayoutTokens.sm) {
            Picker("Reach", selection: $reach) {
                ForEach(Reach.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .help("Local shows the current results and their direct relationships")
            Divider().frame(height: 16)
            Toggle(isOn: $includeFiles) { Image(systemName: "doc.text") }
                .toggleStyle(.button)
                .help(includeFiles ? "Hide files touched by sessions" : "Show files touched by sessions")
            Button { animateZoom(1 / 1.4) } label: { Image(systemName: "minus.magnifyingglass") }.help("Zoom out")
            Button { animateZoom(1.4) } label: { Image(systemName: "plus.magnifyingglass") }.help("Zoom in")
            Button {
                cameraMoved = false
                withAnimation(.spring(duration: 0.6)) { fit() }
            } label: { Image(systemName: "arrow.up.left.and.down.right.magnifyingglass") }.help("Fit graph")
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .foregroundStyle(Surface.ink)
        .padding(.horizontal, LayoutTokens.sm)
        .padding(.vertical, LayoutTokens.xs + 2)
        .background(Surface.paper, in: Capsule())
        .overlay(Capsule().strokeBorder(Surface.hairline, lineWidth: 1))
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .local)
            .onChanged { value in
                if drag == nil {
                    drag = hit(value.startLocation).map(Drag.node) ?? .pan(offset)
                }
                switch drag {
                case .node(let index): simulation.pin(index, at: world(value.location))
                case .pan(let start):
                    cameraMoved = true
                    offset = CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height)
                case nil: break
                }
            }
            .onEnded { _ in
                if case .node(let index) = drag { simulation.release(index) }
                drag = nil
            }
    }

    private func load() async {
        let store = store, includeFiles = includeFiles
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                try RaphaelGraphFacts.load(store, includeFiles: includeFiles)
            }.value
            guard !Task.isCancelled else { return }
            facts = loaded
            loadError = nil
        } catch {
            loadError = "\(error)"
        }
    }

    private func show() {
        guard let facts else { return }
        let next = reach == .global ? facts.graph : facts.graph.local(around: seeds)
        guard Set(next.nodes.map(\.id)) != Set(simulation.graph.nodes.map(\.id))
                || next.edges.count != simulation.graph.edges.count else { return }
        simulation.show(next)
    }

    private func world(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - size.width / 2 - offset.width) / scale,
                y: (point.y - size.height / 2 - offset.height) / scale)
    }

    private func hit(_ point: CGPoint) -> Int? {
        let target = world(point)
        let graph = simulation.graph
        var best: (Int, CGFloat)?
        for (i, position) in simulation.positions.enumerated() where i < graph.nodes.count {
            let node = graph.nodes[i]
            let reach = style.radius(degree: graph.degree(node.id), kind: node.kind) + 4 / scale
            let distance = hypot(position.x - target.x, position.y - target.y)
            if distance <= reach, distance < best?.1 ?? .infinity { best = (i, distance) }
        }
        return best?.0
    }

    private func select(at point: CGPoint) {
        guard let index = hit(point), let facts else { return }
        guard !library.open(simulation.graph.nodes[index], facts: facts, style: style) else { return }
        cameraMoved = true
        let position = simulation.positions[index]
        withAnimation(.spring(duration: 0.5)) {
            offset = CGSize(width: -position.x * scale, height: -position.y * scale)
        }
    }

    private func fit() {
        guard !simulation.positions.isEmpty, size.width > 0, size.height > 0 else { return }
        let xs = simulation.positions.map(\.x), ys = simulation.positions.map(\.y)
        let bounds = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            .insetBy(dx: -40, dy: -40)
        let fitted = min(size.width / bounds.width, (size.height - 80) / bounds.height)
        scale = min(max(fitted, style.zoomRange.lowerBound), 2)
        offset = CGSize(width: -bounds.midX * scale, height: -bounds.midY * scale)
    }

    private func zoom(by factor: CGFloat, around point: CGPoint) {
        let anchor = world(point)
        let next = min(max(scale * factor, style.zoomRange.lowerBound), style.zoomRange.upperBound)
        cameraMoved = true
        scale = next
        offset = CGSize(width: point.x - size.width / 2 - anchor.x * next,
                        height: point.y - size.height / 2 - anchor.y * next)
    }

    private func animateZoom(_ factor: CGFloat) {
        withAnimation(.spring(duration: 0.35)) {
            zoom(by: factor, around: CGPoint(x: size.width / 2, y: size.height / 2))
        }
    }

    private func installScrollMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard let pointer else { return event }
            if event.modifierFlags.contains(.command) || !event.hasPreciseScrollingDeltas {
                let step = event.hasPreciseScrollingDeltas ? 0.01 : 0.08
                zoom(by: exp(event.scrollingDeltaY * step), around: pointer)
            } else {
                cameraMoved = true
                offset = CGSize(width: offset.width + event.scrollingDeltaX, height: offset.height + event.scrollingDeltaY)
            }
            return nil
        }
    }
}

private struct GraphCanvas: View, Animatable {
    var scale: CGFloat
    var offset: CGSize
    let graph: RaphaelGraph
    let positions: [CGPoint]
    let focus: Set<Int>?
    let hovered: Int?
    let selected: Int?
    let style: RaphaelGraphStyle

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(scale, AnimatablePair(offset.width, offset.height)) }
        set {
            scale = newValue.first
            offset = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    var body: some View {
        Canvas { context, size in
            guard positions.count == graph.nodes.count else { return }
            let origin = CGPoint(x: size.width / 2 + offset.width, y: size.height / 2 + offset.height)
            func screen(_ i: Int) -> CGPoint {
                CGPoint(x: origin.x + positions[i].x * scale, y: origin.y + positions[i].y * scale)
            }
            var order: [String: Int] = [:]
            for (i, node) in graph.nodes.enumerated() { order[node.id] = i }

            var plain = Path(), lit = Path()
            for edge in graph.edges {
                guard let a = order[edge.from], let b = order[edge.to] else { continue }
                let isLit = focus.map { $0.contains(a) && $0.contains(b) && (a == hovered || b == hovered) } ?? false
                let curve = style.edgePath(from: screen(a), to: screen(b))
                if isLit { lit.addPath(curve) } else { plain.addPath(curve) }
            }
            let width = style.edgeWidth * min(max(scale, 0.6), 1.6)
            context.stroke(plain, with: .color(style.edge.opacity(focus == nil ? 1 : style.dimmed * 2)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            context.stroke(lit, with: .color(style.edgeFocus), style: StrokeStyle(lineWidth: width * 1.6, lineCap: .round))

            let labelFade = min(max((scale - style.labelScale * 0.75) / (style.labelScale * 0.25), 0), 1)
            let hubFade = min(max((scale - style.hubLabelScale * 0.75) / (style.hubLabelScale * 0.25), 0), 1)
            for (i, node) in graph.nodes.enumerated() {
                let point = screen(i)
                let radius = max(style.radius(degree: graph.degree(node.id), kind: node.kind) * scale, 2)
                guard point.x > -radius - 120, point.x < size.width + radius + 120,
                      point.y > -radius - 40, point.y < size.height + radius + 40 else { continue }
                let dimmed = focus.map { !$0.contains(i) } ?? false
                let shape = style.nodePath(node.kind, at: point, radius: radius)
                var layer = context
                layer.opacity = dimmed ? style.dimmed : 1
                layer.fill(shape, with: .color(style.color(node)))
                layer.stroke(shape, with: .color(style.outline), lineWidth: style.outlineWidth(node.kind))
                if i == selected {
                    layer.stroke(style.ring(at: point, radius: radius * 1.6 + 3), with: .color(style.selection), lineWidth: 1.6)
                }
                if i == hovered {
                    layer.stroke(style.ring(at: point, radius: radius + 3), with: .color(style.edge), lineWidth: 2.5)
                }

                let emphasised = i == hovered || i == selected || (focus?.contains(i) ?? false)
                let degree = graph.degree(node.id)
                let isHub = node.kind == .project && degree >= style.hubMinimumLinks
                let fade = emphasised ? 1 : dimmed ? 0 : isHub ? max(hubFade, labelFade) : labelFade
                guard fade > 0.01 else { continue }
                let title = node.title.count > 40 ? String(node.title.prefix(39)) + "…" : node.title
                var text = layer
                text.opacity = fade
                text.draw(Text(title).font(style.labelFont(node.kind == .project ? 12.5 : 12, emphasised: node.kind == .project))
                            .foregroundStyle(style.label),
                          at: CGPoint(x: point.x, y: point.y + radius + 3), anchor: .top)
            }
        }
    }
}

extension PersonalSearchLibrary {
    /// Opens a related record in the shared inspector without changing the query or display.
    func reveal(_ record: PersonalSearchRecord) {
        if record.kind == .conversation {
            if !conversations.contains(where: { $0.id == record.id }) { conversations.insert(record, at: 0) }
        } else if !memories.contains(where: { $0.id == record.id }) {
            memories.insert(record, at: 0)
        }
        if !results.contains(where: { $0.id == record.id }) {
            scope = .all
            sourceFilter = "All sources"
        }
        selectedID = record.id
    }
}
