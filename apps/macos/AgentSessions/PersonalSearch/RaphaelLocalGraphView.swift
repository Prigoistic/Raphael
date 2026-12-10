import SwiftUI

/// The selected record's recorded connections: its project, nearby sessions, notes and
/// files. Drawn in once per selection, then still.
struct RaphaelLocalGraphView: View {
    @ObservedObject var library: PersonalSearchLibrary
    let record: PersonalSearchRecord
    var style = RaphaelGraphStyle()
    @Environment(\.raphaelGraphStore) private var store
    @State private var facts: RaphaelGraphFacts?
    @State private var scene: Scene?

    nonisolated static let neighbours = 14
    nonisolated static let siblings = 6

    struct Scene: Equatable {
        let centre: String
        let graph: RaphaelGraph
        let positions: [CGPoint]

        static func == (a: Scene, b: Scene) -> Bool {
            a.centre == b.centre && a.graph.nodes == b.graph.nodes && a.graph.edges == b.graph.edges
        }

        var duration: Double { 0.3 + edgeStagger * Double(graph.edges.count) + 0.6 }
        var edgeStagger: Double { min(0.14, 0.9 / Double(max(1, graph.edges.count))) }
        var nodeStagger: Double { min(0.09, 0.6 / Double(max(1, graph.nodes.count))) }

        /// Layout coordinates stretched to fill `size`, leaving room for labels.
        func fitted(to size: CGSize) -> [CGPoint] {
            guard positions.count > 1 else { return positions.map { _ in CGPoint(x: size.width / 2, y: size.height / 2) } }
            let xs = positions.map(\.x), ys = positions.map(\.y)
            let box = CGRect(x: xs.min()!, y: ys.min()!, width: max(xs.max()! - xs.min()!, 1), height: max(ys.max()! - ys.min()!, 1))
            let area = CGRect(x: 90, y: 28, width: max(size.width - 180, 1), height: max(size.height - 72, 1))
            return positions.map { CGPoint(x: area.minX + ($0.x - box.minX) / box.width * area.width,
                                           y: area.minY + ($0.y - box.minY) / box.height * area.height) }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            if let scene {
                DrawIn(trigger: scene.centre, duration: scene.duration) { time in
                    SinopiaCanvas(scene: scene, points: scene.fitted(to: geometry.size), time: time, style: style)
                }
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { open(at: $0, in: scene.fitted(to: geometry.size)) }
            } else if facts != nil {
                Text("No recorded connections yet")
                    .font(RaphaelType.font(14, .italic)).foregroundStyle(Surface.inkSoft)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .task(id: "\(library.sessionCount)|\(library.report.files)") {
            let store = store
            facts = try? await Task.detached(priority: .userInitiated) { try RaphaelGraphFacts.load(store, includeFiles: true) }.value
        }
        .task(id: "\(record.graphNodeID)|\(facts?.graph.nodes.count ?? -1)|\(facts?.graph.edges.count ?? -1)") {
            guard let graph = facts?.graph else { return }
            let centre = record.graphNodeID
            let next = await Task.detached(priority: .userInitiated) { Self.layout(graph, around: centre) }.value
            guard !Task.isCancelled else { return }
            if next != scene { scene = next }
        }
    }

    private var accessibilitySummary: Text {
        guard let scene else { return Text("No recorded connections") }
        return Text("Connections: \(scene.graph.nodes.filter { $0.id != scene.centre }.map(\.title).joined(separator: ", "))")
    }

    nonisolated static func layout(_ graph: RaphaelGraph, around centre: String) -> Scene? {
        let local = graph.neighbourhood(of: centre, neighbours: neighbours, siblings: siblings)
        guard local.nodes.count > 1 else { return nil }
        let order = Dictionary(uniqueKeysWithValues: local.nodes.enumerated().map { ($1.id, $0) })
        let springs = local.edges.compactMap { edge in order[edge.from].flatMap { a in order[edge.to].map { (a, $0) } } }
        var layout = RaphaelGraphLayout(count: local.nodes.count, springs: springs)
        var ticks = 0
        while !layout.isAtRest && ticks < 600 { layout.tick(); ticks += 1 }
        return Scene(centre: centre, graph: local, positions: layout.positions.map { CGPoint(x: $0.x, y: $0.y) })
    }

    private func open(at point: CGPoint, in points: [CGPoint]) {
        guard let scene, let facts else { return }
        let hit = points.enumerated().min { hypot($0.element.x - point.x, $0.element.y - point.y) < hypot($1.element.x - point.x, $1.element.y - point.y) }
        guard let hit, hypot(hit.element.x - point.x, hit.element.y - point.y) < 18 else { return }
        let node = scene.graph.nodes[hit.offset]
        guard node.id != scene.centre else { return }
        _ = library.open(node, facts: facts, style: style)
    }
}

private struct SinopiaCanvas: View {
    let scene: RaphaelLocalGraphView.Scene
    let points: [CGPoint]
    let time: Double
    let style: RaphaelGraphStyle

    var body: some View {
        Canvas { context, _ in
            let graph = scene.graph
            var order: [String: Int] = [:]
            for (i, node) in graph.nodes.enumerated() { order[node.id] = i }
            for (k, edge) in graph.edges.enumerated() {
                guard let a = order[edge.from], let b = order[edge.to] else { continue }
                let t = min(1, max(0, (time - 0.3 - Double(k) * scene.edgeStagger) / 0.6))
                guard t > 0 else { continue }
                context.stroke(style.edgePath(from: points[a], to: points[b], progress: t), with: .color(style.edge),
                               style: StrokeStyle(lineWidth: style.edgeWidth, lineCap: .round))
            }
            for (i, node) in graph.nodes.enumerated() {
                let t = min(1, max(0, (time - Double(i) * scene.nodeStagger) / 0.4))
                guard t > 0 else { continue }
                let isCentre = node.id == scene.centre
                let radius: CGFloat = isCentre ? 9 : node.kind == .project ? 10 : node.kind == .file ? 4 : 5
                var layer = context
                layer.opacity = t
                let shape = style.nodePath(node.kind, at: points[i], radius: radius)
                layer.fill(shape, with: .color(style.color(node)))
                layer.stroke(shape, with: .color(style.outline), lineWidth: style.outlineWidth(node.kind))
                if isCentre {
                    layer.stroke(style.ring(at: points[i], radius: radius * 1.6), with: .color(style.selection), lineWidth: 1.5)
                }
                let title = node.title.count > 34 ? String(node.title.prefix(33)) + "…" : node.title
                let upright = isCentre || node.kind == .project
                layer.draw(Text(title).font(style.labelFont(upright ? 13 : 12, emphasised: upright)).foregroundStyle(style.label),
                           at: CGPoint(x: points[i].x, y: points[i].y + radius * (isCentre ? 1.6 : 1) + 3), anchor: .top)
            }
        }
    }
}
