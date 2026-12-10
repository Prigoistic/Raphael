import Foundation

struct SessionSummary: Equatable {
    let id: String
    let agent: String
    let title: String
    let cwd: String?
    let repo: String?
    let model: String?
    let path: String
    let start: Date?
    let end: Date?
    let messages: Int
    let parentID: String?
    var snippet: String?
}

final class SessionStore {
    private let db: ReadOnlyDatabase
    private let hasDialogue: Bool

    init(url: URL) throws {
        db = try ReadOnlyDatabase(url: url)
        hasDialogue = db.hasTable("session_dialogue")
    }

    private static let columns = """
    m.session_id, m.source, COALESCE(NULLIF(m.custom_title,''), m.title, ''), m.cwd, m.repo, m.model, m.path,
    m.start_ts, m.end_ts, COALESCE(m.messages,0), m.parent_session_id
    """

    private static func summary(_ row: ReadOnlyDatabase.Row, snippet: Int32? = nil) -> SessionSummary {
        func date(_ c: Int32) -> Date? { row.int(c).flatMap { $0 > 0 ? Date(timeIntervalSince1970: TimeInterval($0)) : nil } }
        return SessionSummary(
            id: row.string(0) ?? "", agent: row.string(1) ?? "", title: row.string(2) ?? "",
            cwd: row.string(3), repo: row.string(4), model: row.string(5), path: row.string(6) ?? "",
            start: date(7), end: date(8), messages: Int(row.int(9) ?? 0), parentID: row.string(10),
            snippet: snippet.flatMap { row.string($0) })
    }

    private static func scope(agent: String?, project: String?, bindings: inout [Any?]) -> String {
        var clauses = ["m.is_housekeeping = 0", "COALESCE(m.subagent_type, '') != 'guardian'"]
        if let agent { clauses.append("m.source = ?"); bindings.append(agent) }
        if let project {
            clauses.append("(m.cwd = ? OR m.cwd LIKE ? ESCAPE '\\' OR m.repo = ?)")
            let escaped = project.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
            bindings += [project, escaped + "/%", (project as NSString).lastPathComponent]
        }
        return clauses.joined(separator: " AND ")
    }

    func search(_ query: String, agent: String?, project: String?, limit: Int) throws -> [SessionSummary] {
        try ftsSearch(query, agent: agent, project: project, limit: limit).map { hit in
            var hit = hit
            if let turn = try dialogue(for: hit.id).flatMap({ Self.matchingTurn(in: $0, query: query) }) {
                hit.snippet = "\(turn.role): \(turn.text)"
            }
            return hit
        }
    }

    static func matchingTurn(in record: SessionDialogueRecord, query: String) -> SessionDialogueRecord.Turn? {
        let terms = query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !terms.isEmpty else { return nil }
        let candidates = record.turns.filter { $0.text != SessionDialogueRecord.withheld }
        return candidates.max { a, b in score(a.text, terms) < score(b.text, terms) }.flatMap { score($0.text, terms) > 0 ? $0 : nil }
    }

    private static func score(_ text: String, _ terms: [String]) -> Int {
        let lower = text.lowercased()
        return terms.filter { lower.contains($0) }.count
    }

    private func ftsSearch(_ query: String, agent: String?, project: String?, limit: Int) throws -> [SessionSummary] {
        guard let match = PersonalMemoryIndex.matchExpression(query) else { return [] }
        var bindings: [Any?] = [match]
        let filter = Self.scope(agent: agent, project: project, bindings: &bindings)
        bindings.append(limit)
        return try db.rows("""
            SELECT \(Self.columns), snippet(session_search_fts, 0, '', '', ' … ', 24)
            FROM session_search_fts
            JOIN session_search s ON s.rowid = session_search_fts.rowid
            JOIN session_meta m ON m.session_id = s.session_id
            WHERE session_search_fts MATCH ? AND \(filter)
            ORDER BY bm25(session_search_fts), m.end_ts DESC
            LIMIT ?
            """, bindings) { Self.summary($0, snippet: 11) }
    }

    func recent(agent: String?, project: String?, limit: Int) throws -> [SessionSummary] {
        var bindings: [Any?] = []
        let filter = Self.scope(agent: agent, project: project, bindings: &bindings)
        bindings.append(limit)
        return try db.rows("""
            SELECT \(Self.columns) FROM session_meta m WHERE \(filter)
            ORDER BY COALESCE(m.end_ts, m.start_ts) DESC LIMIT ?
            """, bindings) { Self.summary($0) }
    }

    func session(matching prefix: String) throws -> [SessionSummary] {
        let escaped = prefix.replacingOccurrences(of: "%", with: "").replacingOccurrences(of: "_", with: "\\_")
        return try db.rows("""
            SELECT \(Self.columns) FROM session_meta m
            WHERE m.is_housekeeping = 0 AND (m.session_id = ? OR m.session_id LIKE ? ESCAPE '\\')
            LIMIT 2
            """, [prefix, escaped + "%"]) { Self.summary($0) }
    }

    func children(of id: String) throws -> [SessionSummary] {
        try db.rows("SELECT \(Self.columns) FROM session_meta m WHERE m.parent_session_id = ? AND m.is_housekeeping = 0 ORDER BY m.start_ts LIMIT 20",
                    [id]) { Self.summary($0) }
    }

    func dialogue(for id: String) throws -> SessionDialogueRecord? {
        guard hasDialogue else { return nil }
        return try db.rows("SELECT record FROM session_dialogue WHERE session_id = ?", [id]) { row in
            row.string(0).flatMap { try? JSONDecoder.sessionDialogue.decode(SessionDialogueRecord.self, from: Data($0.utf8)) }
        }.first
    }
}
