import Foundation

/// Relationships Raphael has recorded, and nothing inferred. Shared with `raphael related`.
struct RaphaelGraph: Sendable {
    enum NodeKind: String, Sendable, CaseIterable {
        case session, project, memory, instruction, file
    }

    enum EdgeKind: String, Sendable {
        case inProject, subagentOf, linksTo, touched

        func label(outgoing: Bool) -> String {
            switch self {
            case .inProject: outgoing ? "in project" : "contains"
            case .subagentOf: outgoing ? "subagent of" : "parent of"
            case .linksTo: outgoing ? "links to" : "linked from"
            case .touched: outgoing ? "touched" : "touched by"
            }
        }
    }

    struct Session: Sendable {
        var id: String
        var agent: String
        var title: String
        var cwd: String?
        var repo: String?
        var path: String
        var parentID: String?
        var isHousekeeping = false
        var subagentType: String?
        var lastActivity: Date?

        var isListed: Bool { !isHousekeeping && subagentType != "guardian" }
    }

    struct Document: Sendable {
        var path: String
        var kind: NodeKind
        var title: String
        var source: String
        var firstLine: Int
        var lastLine: Int
        var text: String
    }

    struct Node: Identifiable, Hashable, Sendable {
        let id: String
        let kind: NodeKind
        let title: String
        let agent: String?
        let path: String?
        var line: Int?
    }

    struct Edge: Hashable, Sendable {
        let from: String
        let to: String
        let kind: EdgeKind
    }

    struct Neighbour: Hashable, Sendable {
        let node: Node
        let edge: EdgeKind
        let outgoing: Bool
        var relation: String { edge.label(outgoing: outgoing) }
    }

    static func sessionID(_ id: String) -> String { "session:" + id }
    static func projectID(_ path: String) -> String { "project:" + path }
    static func documentID(_ path: String) -> String { "doc:" + path }
    static func fileID(_ path: String) -> String { "file:" + path }

    private(set) var nodes: [Node] = []
    private(set) var edges: [Edge] = []
    private var index: [String: Int] = [:]
    private var adjacency: [String: [(String, EdgeKind, Bool)]] = [:]

    func node(_ id: String) -> Node? { index[id].map { nodes[$0] } }

    func degree(_ id: String) -> Int { adjacency[id]?.count ?? 0 }

    func neighbours(of id: String) -> [Neighbour] {
        (adjacency[id] ?? []).compactMap { other, kind, outgoing in
            node(other).map { Neighbour(node: $0, edge: kind, outgoing: outgoing) }
        }
    }

    /// The seeds plus every node one edge away, with the edges among them.
    func local(around seeds: Set<String>) -> RaphaelGraph {
        let present = seeds.filter { index[$0] != nil }
        var keep = present
        for seed in present { for (other, _, _) in adjacency[seed] ?? [] { keep.insert(other) } }
        return induced(keep)
    }

    /// One node, up to `neighbours` nodes one edge away, and up to `siblings` other
    /// members of each project among them.
    func neighbourhood(of id: String, neighbours: Int, siblings: Int) -> RaphaelGraph {
        guard index[id] != nil else { return RaphaelGraph() }
        var keep: Set<String> = [id]
        for (other, _, _) in (adjacency[id] ?? []).prefix(neighbours) {
            keep.insert(other)
            guard node(other)?.kind == .project else { continue }
            for (sibling, _, _) in (adjacency[other] ?? []).filter({ $0.0 != id }).prefix(siblings) { keep.insert(sibling) }
        }
        return induced(keep)
    }

    private func induced(_ keep: Set<String>) -> RaphaelGraph {
        var graph = RaphaelGraph()
        for node in nodes where keep.contains(node.id) { graph.add(node) }
        for edge in edges where keep.contains(edge.from) && keep.contains(edge.to) { graph.connect(edge) }
        return graph
    }

    init() {}

    init(sessions: [Session], documents: [Document], touched: [String: [String]] = [:], home: String) {
        let listed = sessions.filter(\.isListed)
        var projects: [String: String?] = [:]
        for session in listed {
            add(Node(id: Self.sessionID(session.id), kind: .session, title: session.title,
                     agent: session.agent, path: session.path))
            guard let cwd = Self.projectPath(session.cwd) else { continue }
            let repo = session.repo.flatMap { $0.isEmpty ? nil : $0 }
            projects[cwd] = (projects[cwd] ?? nil) ?? repo
        }
        for (path, repo) in projects.sorted(by: { $0.key < $1.key }) {
            add(Node(id: Self.projectID(path), kind: .project, title: repo ?? (path as NSString).lastPathComponent,
                     agent: nil, path: path))
        }
        for session in listed {
            let id = Self.sessionID(session.id)
            if let cwd = Self.projectPath(session.cwd) {
                connect(Edge(from: id, to: Self.projectID(cwd), kind: .inProject))
            }
            if let parentID = session.parentID, let parent = Self.parent(parentID, among: listed) {
                connect(Edge(from: id, to: Self.sessionID(parent.id), kind: .subagentOf))
            }
        }

        let paths = Set(documents.map(\.path))
        let resolver = LinkResolver(paths: paths, home: home)
        let containers = projects.keys.filter { !Self.contains($0, home) }
        var claudeFolders: [String: [String]] = [:]
        for project in projects.keys { claudeFolders[Self.claudeProjectFolder(project), default: []].append(project) }
        for document in documents {
            add(Node(id: Self.documentID(document.path), kind: document.kind, title: document.title,
                     agent: nil, path: document.path, line: document.firstLine))
        }
        for document in documents {
            let id = Self.documentID(document.path)
            if let project = Self.project(for: document.path, containers: containers, claudeFolders: claudeFolders) {
                connect(Edge(from: id, to: Self.projectID(project), kind: .inProject))
            }
            for target in resolver.links(in: document.text, from: document.path) {
                connect(Edge(from: id, to: Self.documentID(target), kind: .linksTo))
            }
        }

        for session in listed {
            for path in touched[session.id] ?? [] {
                let target: String
                if paths.contains(path) {
                    target = Self.documentID(path)
                } else {
                    target = Self.fileID(path)
                    add(Node(id: target, kind: .file, title: (path as NSString).lastPathComponent, agent: nil, path: path))
                }
                connect(Edge(from: Self.sessionID(session.id), to: target, kind: .touched))
            }
        }
    }

    private mutating func add(_ node: Node) {
        guard index[node.id] == nil else { return }
        index[node.id] = nodes.count
        nodes.append(node)
    }

    private mutating func connect(_ edge: Edge) {
        guard edge.from != edge.to, index[edge.from] != nil, index[edge.to] != nil,
              !(adjacency[edge.from] ?? []).contains(where: { $0.0 == edge.to }) else { return }
        edges.append(edge)
        adjacency[edge.from, default: []].append((edge.to, edge.kind, true))
        adjacency[edge.to, default: []].append((edge.from, edge.kind, false))
    }

    private static func projectPath(_ cwd: String?) -> String? {
        guard let cwd, cwd.hasPrefix("/"), cwd != "/" else { return nil }
        return cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd
    }

    /// Providers record the parent's own id, which Raphael's transcript file name ends with.
    private static func parent(_ parentID: String, among sessions: [Session]) -> Session? {
        sessions.first { $0.id == parentID } ?? sessions.first { session in
            let stem = ((session.path as NSString).lastPathComponent as NSString).deletingPathExtension
            return stem == parentID || stem.hasSuffix("-" + parentID)
        }
    }

    private static func contains(_ directory: String, _ path: String) -> Bool {
        path == directory || path.hasPrefix(directory + "/")
    }

    /// Claude Code keeps per-project memory in `~/.claude/projects/<cwd with every non-alphanumeric as ->`.
    static func claudeProjectFolder(_ cwd: String) -> String {
        String(cwd.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? Character($0) : "-" })
    }

    private static func project(for path: String, containers: [String], claudeFolders: [String: [String]]) -> String? {
        if let deepest = containers.filter({ contains($0, path) }).max(by: { $0.count < $1.count }) { return deepest }
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard let i = parts.indices.first(where: { $0 + 2 < parts.count && parts[$0] == ".claude" && parts[$0 + 1] == "projects" }),
              let owners = claudeFolders[String(parts[i + 2])], owners.count == 1 else { return nil }
        return owners[0]
    }
}

/// Markdown `[text](target)` and `[[wikilinks]]`, resolved only to indexed files.
struct LinkResolver: Sendable {
    private let paths: Set<String>
    private let home: String
    private let byName: [String: [String]]

    private static let markdown = try! NSRegularExpression(pattern: #"\[[^\]\n]*\]\(\s*<?([^)>\s]+)>?(?:\s+"[^"]*")?\s*\)"#)
    private static let wiki = try! NSRegularExpression(pattern: #"\[\[([^\]\n]+)\]\]"#)

    init(paths: Set<String>, home: String) {
        self.paths = paths
        self.home = home
        var byName: [String: [String]] = [:]
        for path in paths {
            let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
            byName[name, default: []].append(path)
        }
        self.byName = byName
    }

    func links(in text: String, from path: String) -> [String] {
        let directory = (path as NSString).deletingLastPathComponent
        let range = NSRange(text.startIndex..., in: text)
        var found: [String] = []
        for match in Self.markdown.matches(in: text, range: range) {
            guard let r = Range(match.range(at: 1), in: text) else { continue }
            if let target = resolveMarkdown(String(text[r]), directory: directory) { found.append(target) }
        }
        for match in Self.wiki.matches(in: text, range: range) {
            guard let r = Range(match.range(at: 1), in: text) else { continue }
            if let target = resolveWiki(String(text[r]), directory: directory) { found.append(target) }
        }
        var seen: Set<String> = [path]
        return found.filter { seen.insert($0).inserted }
    }

    private func resolveMarkdown(_ raw: String, directory: String) -> String? {
        guard !raw.hasPrefix("#"), !raw.contains("://"), !raw.lowercased().hasPrefix("mailto:") else { return nil }
        var target = String(raw.prefix { $0 != "#" && $0 != "?" })
        target = target.removingPercentEncoding ?? target
        guard !target.isEmpty else { return nil }
        let absolute: String
        if target.hasPrefix("/") { absolute = target }
        else if target.hasPrefix("~/") { absolute = home + target.dropFirst() }
        else { absolute = directory + "/" + target }
        let standard = Self.normalized(absolute)
        if paths.contains(standard) { return standard }
        if (standard as NSString).pathExtension.isEmpty, paths.contains(standard + ".md") { return standard + ".md" }
        return nil
    }

    /// Resolves `.` and `..` lexically, so the result keeps the indexed spelling of the path.
    private static func normalized(_ path: String) -> String {
        var parts: [Substring] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." { continue }
            if part == ".." { _ = parts.popLast() } else { parts.append(part) }
        }
        return "/" + parts.joined(separator: "/")
    }

    private func resolveWiki(_ raw: String, directory: String) -> String? {
        let name = String(raw.prefix { $0 != "|" && $0 != "#" }).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let base = (((name as NSString).lastPathComponent) as NSString)
        let key = (base.pathExtension.lowercased() == "md" ? base.deletingPathExtension : base as String).lowercased()
        var candidates = byName[key] ?? []
        if name.contains("/") {
            let suffix = "/" + (name.lowercased().hasSuffix(".md") ? name : name + ".md").lowercased()
            candidates = candidates.filter { $0.lowercased().hasSuffix(suffix) }
        }
        if let sibling = candidates.first(where: { ($0 as NSString).deletingLastPathComponent == directory }) { return sibling }
        return candidates.count == 1 ? candidates[0] : nil
    }
}
