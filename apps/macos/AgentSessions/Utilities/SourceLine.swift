import Foundation

/// The quiet line that ends every result and assistant turn: where it came from, as a
/// short path, and the line when the source records one. Nothing here is estimated.
enum SourceLine {
    /// Agents whose transcript parsers number events by JSONL line (`<sha256>-NNNN`).
    static let lineNumberedAgents: Set<String> = ["codex", "claude", "cursor"]

    static func text(path: String, agent: String?, project: String?, line: Int?) -> String {
        shortPath(path, agent: agent, project: project) + (line.map { " · line \($0)" } ?? "")
    }

    /// `codex/2026/12/08` for a dated transcript folder, `claude/ingest-service` when the
    /// session's project is known, `ingest-service/AGENTS.md` for a file.
    static func shortPath(_ path: String, agent: String?, project: String?) -> String {
        let url = URL(fileURLWithPath: path)
        let folders = url.deletingLastPathComponent().pathComponents
        guard let agent else {
            return folders.count > 1 ? "\(folders.last!)/\(url.lastPathComponent)" : url.lastPathComponent
        }
        if let day = datedFolder(folders) { return "\(agent)/\(day)" }
        if let project, !project.isEmpty { return "\(agent)/\(URL(fileURLWithPath: project).lastPathComponent)" }
        return "\(agent)/\(url.lastPathComponent)"
    }

    /// The line an event was read from, for agents whose event IDs carry it.
    static func line(eventID: String?, agent: String?) -> Int? {
        guard let eventID, let agent, lineNumberedAgents.contains(agent) else { return nil }
        let parts = eventID.split(separator: "-")
        guard parts.count >= 2, parts[0].count == 64, parts[0].allSatisfy(\.isHexDigit),
              parts[1].count >= 4, let line = Int(parts[1]), line > 0 else { return nil }
        return line
    }

    private static func datedFolder(_ folders: [String]) -> String? {
        guard folders.count >= 3 else { return nil }
        let tail = folders.suffix(3).map { $0 }
        let shape = [4, 2, 2]
        guard zip(tail, shape).allSatisfy({ $0.count == $1 && $0.allSatisfy(\.isNumber) }) else { return nil }
        return tail.joined(separator: "/")
    }
}
