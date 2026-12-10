import SwiftUI

/// The selected record's connections, the links it opens and its details. The graph
/// draws in once per selection, then stays still.
struct RaphaelInspector: View {
    @ObservedObject var library: PersonalSearchLibrary
    let record: PersonalSearchRecord
    var style = RaphaelGraphStyle()
    @Environment(\.raphaelGraphStore) private var store
    @State private var facts: RaphaelGraphFacts?
    @State private var scene: RaphaelLocalGraph.Scene?

    static let graphHeight: CGFloat = 292

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading("Connections")
                graphCard
                if !linked.isEmpty {
                    heading("Linked").padding(.top, LayoutTokens.xl)
                    ForEach(linked) { node in
                        Button { if let facts { _ = library.open(node, facts: facts, style: style) } } label: {
                            HStack(spacing: 10) {
                                AgentDot(color: style.color(node))
                                Text(node.title).lineLimit(1).truncationMode(.tail)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 13)).foregroundStyle(Ink.primary)
                            .padding(.leading, 2).frame(height: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                heading("Details").padding(.top, LayoutTokens.xl)
                ForEach(details, id: \.0) { key, value in
                    HStack(spacing: LayoutTokens.md) {
                        Text(key).font(.system(size: 12.5)).foregroundStyle(Ink.secondary)
                        Spacer(minLength: 0)
                        Text(value).font(.system(size: 12, design: .monospaced)).foregroundStyle(Ink.primary)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                    .frame(height: 28)
                }
            }
            .padding(.horizontal, LayoutTokens.lg).padding(.top, LayoutTokens.xl - 4).padding(.bottom, LayoutTokens.xl)
        }
        .scrollIndicators(.never)
        .background(Surface.window)
        .task(id: "\(library.sessionCount)|\(library.report.files)") {
            let store = store
            facts = try? await Task.detached(priority: .userInitiated) { try RaphaelGraphFacts.load(store, includeFiles: true) }.value
        }
        .task(id: "\(record.graphNodeID)|\(facts?.graph.nodes.count ?? -1)|\(facts?.graph.edges.count ?? -1)") {
            guard let graph = facts?.graph else { return }
            let centre = record.graphNodeID
            let next = await Task.detached(priority: .userInitiated) { RaphaelLocalGraph.layout(graph, around: centre) }.value
            guard !Task.isCancelled else { return }
            if next != scene { scene = next }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 12)).foregroundStyle(Ink.muted).padding(.bottom, LayoutTokens.md)
    }

    private var graphCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geometry in
                if let scene, scene.centre == record.graphNodeID {
                    let points = scene.fitted(to: geometry.size)
                    DrawIn(trigger: scene.centre, duration: RaphaelLocalGraph.Scene.duration) { time in
                        LocalGraphCanvas(scene: scene, points: points, time: time, style: style,
                                         centreLabel: record.kind == .conversation ? "this conversation" : "this file")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { open(at: $0, in: points) }
                } else if facts != nil {
                    Text("No recorded connections yet")
                        .font(.system(size: 12)).foregroundStyle(Ink.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: Self.graphHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
            if let scene {
                RaphaelGraphLegend(nodes: scene.graph.nodes, style: style, kinds: [.memory])
                    .padding(.horizontal, LayoutTokens.md).padding(.bottom, LayoutTokens.md)
            }
        }
        .background(Surface.deepest, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Surface.hairline, lineWidth: 1))
    }

    /// Sessions and notes in the drawing: direct links first, then others from the same project.
    private var linked: [RaphaelGraph.Node] {
        guard let scene, scene.centre == record.graphNodeID else { return [] }
        let direct = Set(scene.graph.neighbours(of: scene.centre).map(\.node.id))
        return scene.graph.nodes
            .filter { $0.id != scene.centre && $0.kind != .project && $0.kind != .file }
            .sorted { direct.contains($0.id) && !direct.contains($1.id) }
            .prefix(6).map { $0 }
    }

    private var details: [(String, String)] {
        var rows: [(String, String)] = []
        if record.kind == .conversation {
            if let facts, facts.graph.node(record.graphNodeID) != nil {
                let touched = facts.graph.neighbours(of: record.graphNodeID).filter { $0.edge == .touched && $0.outgoing }.count
                rows.append(("Files touched", "\(touched)"))
            }
            if let project = record.project { rows.append(("Folder", (project as NSString).abbreviatingWithTildeInPath)) }
            if let id = record.sessionID {
                rows.append(("Session", id.count > 10 ? "\(id.prefix(5))…\(id.suffix(3))" : id))
            }
        } else {
            rows.append(("Kind", record.kind.rawValue))
            if let line = record.line { rows.append(("Lines", record.endLine.map { "\(line)–\($0)" } ?? "\(line)")) }
            rows.append(("File", (record.path as NSString).abbreviatingWithTildeInPath))
        }
        rows.append(("Modified", record.modified.formatted(date: .abbreviated, time: .shortened)))
        return rows
    }

    private var accessibilitySummary: Text {
        guard let scene else { return Text("No recorded connections") }
        return Text("Connections: \(scene.graph.nodes.filter { $0.id != scene.centre }.map(\.title).joined(separator: ", "))")
    }

    private func open(at point: CGPoint, in points: [CGPoint]) {
        guard let scene, let facts else { return }
        let hit = points.enumerated().min { hypot($0.element.x - point.x, $0.element.y - point.y) < hypot($1.element.x - point.x, $1.element.y - point.y) }
        guard let hit, hypot(hit.element.x - point.x, hit.element.y - point.y) < 16 else { return }
        let node = scene.graph.nodes[hit.offset]
        guard node.id != scene.centre else { return }
        _ = library.open(node, facts: facts, style: style)
    }
}

/// The one-hop neighbourhood of a record, laid out once and fitted to its card.
enum RaphaelLocalGraph {
    static let neighbours = 14
    static let siblings = 6

    struct Scene: Equatable {
        let centre: String
        let graph: RaphaelGraph
        let positions: [CGPoint]

        static func == (a: Scene, b: Scene) -> Bool {
            a.centre == b.centre && a.graph.nodes == b.graph.nodes && a.graph.edges == b.graph.edges
        }

        static let duration = 0.6

        /// Layout coordinates stretched to fill `size`, leaving room for labels.
        func fitted(to size: CGSize) -> [CGPoint] {
            guard positions.count > 1 else { return positions.map { _ in CGPoint(x: size.width / 2, y: size.height / 2) } }
            let xs = positions.map(\.x), ys = positions.map(\.y)
            let box = CGRect(x: xs.min()!, y: ys.min()!, width: max(xs.max()! - xs.min()!, 1), height: max(ys.max()! - ys.min()!, 1))
            let area = CGRect(x: 40, y: 24, width: max(size.width - 80, 1), height: max(size.height - 60, 1))
            return positions.map { CGPoint(x: area.minX + ($0.x - box.minX) / box.width * area.width,
                                           y: area.minY + ($0.y - box.minY) / box.height * area.height) }
        }
    }

    static func layout(_ graph: RaphaelGraph, around centre: String) -> Scene? {
        let local = graph.neighbourhood(of: centre, neighbours: neighbours, siblings: siblings)
        guard local.nodes.count > 1 else { return nil }
        let order = Dictionary(uniqueKeysWithValues: local.nodes.enumerated().map { ($1.id, $0) })
        let springs = local.edges.compactMap { edge in order[edge.from].flatMap { a in order[edge.to].map { (a, $0) } } }
        var layout = RaphaelGraphLayout(count: local.nodes.count, springs: springs)
        var ticks = 0
        while !layout.isAtRest && ticks < 600 { layout.tick(); ticks += 1 }
        return Scene(centre: centre, graph: local, positions: layout.positions.map { CGPoint(x: $0.x, y: $0.y) })
    }
}

/// Edges from the current item are brighter; everything else is faint. Nodes take
/// their agent's colour, the project is white and the current node is ringed in the accent.
private struct LocalGraphCanvas: View {
    let scene: RaphaelLocalGraph.Scene
    let points: [CGPoint]
    let time: Double
    let style: RaphaelGraphStyle
    let centreLabel: String

    var body: some View {
        Canvas { context, size in
            let graph = scene.graph
            let progress = min(1, max(0, time / RaphaelLocalGraph.Scene.duration))
            let eased = 1 - pow(1 - progress, 3)
            var order: [String: Int] = [:]
            for (i, node) in graph.nodes.enumerated() { order[node.id] = i }
            let direct = Set(graph.neighbours(of: scene.centre).map(\.node.id))
            for edge in graph.edges {
                guard let a = order[edge.from], let b = order[edge.to] else { continue }
                let lead = edge.from == scene.centre || edge.to == scene.centre
                let path = edge.to == scene.centre
                    ? style.edgePath(from: points[b], to: points[a], progress: eased)
                    : style.edgePath(from: points[a], to: points[b], progress: eased)
                context.stroke(path, with: .color(lead ? style.edgeFocus : style.edge),
                               style: StrokeStyle(lineWidth: lead ? style.focusWidth : style.edgeWidth, lineCap: .round))
            }
            var layer = context
            layer.opacity = eased
            for (i, node) in graph.nodes.enumerated() {
                let isCentre = node.id == scene.centre
                let radius: CGFloat = isCentre ? 6.5 : node.kind == .project ? 5 : direct.contains(node.id) ? 4 : 2.5
                layer.fill(style.circle(at: points[i], radius: radius), with: .color(style.color(node)))
                if isCentre {
                    layer.stroke(style.circle(at: points[i], radius: radius + 3.5), with: .color(style.selection), lineWidth: 1)
                }
                guard isCentre || node.kind == .project || (direct.contains(node.id) && node.kind != .file) else { continue }
                let title = isCentre ? centreLabel : node.title.count > 18 ? String(node.title.prefix(17)) + "…" : node.title
                let label = layer.resolve(Text(title).font(style.labelFont(11)).foregroundStyle(isCentre ? style.labelFocus : style.label))
                let half = label.measure(in: size).width / 2 + 4
                let x = min(max(points[i].x, half), size.width - half)
                layer.draw(label, at: CGPoint(x: x, y: points[i].y + radius + (isCentre ? 6 : 3)), anchor: .top)
            }
        }
    }
}

/// A one-time draw-in clock: `content` receives the seconds since `trigger` last
/// changed until `duration` passes, then the view stops updating.
struct DrawIn<Content: View>: View {
    var trigger: AnyHashable = 0
    let duration: Double
    @ViewBuilder var content: (Double) -> Content
    @State private var elapsed = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(elapsed)
            .task(id: trigger) {
                guard !reduceMotion else { elapsed = .infinity; return }
                let start = ContinuousClock.now
                elapsed = 0
                while elapsed < duration {
                    do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                    elapsed = (ContinuousClock.now - start) / .seconds(1)
                }
            }
    }
}
