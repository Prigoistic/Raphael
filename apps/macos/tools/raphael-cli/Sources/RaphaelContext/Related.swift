import Foundation

extension ContextService {
    public func related(id: String, includeFiles: Bool = false) throws -> String {
        let store = RaphaelGraphStore(sessions: paths.sessions, memories: paths.memories)
        let graph = try store.graph(includeFiles: includeFiles)
        let node = try Self.resolve(id, in: graph)
        let lines = graph.neighbours(of: node.id)
            .filter { $0.node.kind == .session || $0.node.path.map(LocalAPIExportPolicy.safePath) ?? true }
            .sorted { ($0.node.kind.rawValue, $0.node.title) < ($1.node.kind.rawValue, $1.node.title) }
            .map { "\(Self.line(for: $0.node)) · \($0.relation)" }
        guard !lines.isEmpty else { return "No recorded relationships for \(Self.line(for: node))." }
        return lines.joined(separator: "\n")
    }

    static func resolve(_ raw: String, in graph: RaphaelGraph) throws -> RaphaelGraph.Node {
        let id = raw.hasPrefix("s:") ? String(raw.dropFirst(2)) : raw
        if !id.hasPrefix("/") {
            let matches = graph.nodes.filter { $0.kind == .session && $0.id.hasPrefix(RaphaelGraph.sessionID(id)) }
            guard let first = matches.first else { throw ContextError("No session \(raw) in the graph.") }
            guard matches.count == 1 else { throw ContextError("\(raw) matches several sessions; give more characters.") }
            return first
        }
        var path = id
        if let colon = path.lastIndex(of: ":"), Int(path[path.index(after: colon)...]) != nil { path = String(path[..<colon]) }
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        for candidate in [RaphaelGraph.documentID(path), RaphaelGraph.projectID(path), RaphaelGraph.fileID(path)] {
            if let node = graph.node(candidate) { return node }
        }
        throw ContextError("\(raw) is not a session, project, memory or instruction in the graph.")
    }

    private static func line(for node: RaphaelGraph.Node) -> String {
        let title = LocalAPIExportPolicy.safeText(node.title) ? clean(node.title, 90) : SessionDialogueRecord.withheld
        let path = node.path ?? ""
        switch node.kind {
        case .session:
            let session = String(node.id.dropFirst(RaphaelGraph.sessionID("").count))
            return "[\(SessionShare.reference(session))] session · \(node.agent ?? "agent") — \(title)"
        case .memory, .instruction:
            return "[\(path):\(node.line ?? 1)] \(node.kind.rawValue) — \(title)"
        case .project, .file:
            return "[\(path)] \(node.kind.rawValue) — \(title)"
        }
    }
}
