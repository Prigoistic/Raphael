import Foundation
import SQLite3

/// Reads graph facts from Raphael's session and memory indexes, opened read-only.
struct RaphaelGraphStore: Sendable {
    var sessions: URL
    var memories: URL

    init(root: URL) {
        sessions = root.appendingPathComponent("index.db")
        memories = root.appendingPathComponent("memories.sqlite")
    }

    init(sessions: URL, memories: URL) {
        self.sessions = sessions
        self.memories = memories
    }

    static var standard: RaphaelGraphStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return RaphaelGraphStore(root: support.appendingPathComponent("Raphael", isDirectory: true))
    }

    func graph(includeFiles: Bool, home: String = NSHomeDirectory()) throws -> RaphaelGraph {
        RaphaelGraph(sessions: try loadSessions(), documents: try loadDocuments(),
                     touched: includeFiles ? try loadTouched() : [:], home: home)
    }

    func loadSessions() throws -> [RaphaelGraph.Session] {
        guard FileManager.default.fileExists(atPath: sessions.path) else { return [] }
        return try Self.rows(sessions, """
            SELECT session_id, source, COALESCE(NULLIF(custom_title,''), title, ''), cwd, repo, path,
                   parent_session_id, is_housekeeping, subagent_type, COALESCE(end_ts, start_ts, 0)
            FROM session_meta
            """) { row in
            RaphaelGraph.Session(id: row.text(0) ?? "", agent: row.text(1) ?? "", title: row.text(2) ?? "",
                                 cwd: row.text(3), repo: row.text(4), path: row.text(5) ?? "",
                                 parentID: row.text(6), isHousekeeping: row.int(7) != 0, subagentType: row.text(8),
                                 lastActivity: row.int(9) > 0 ? Date(timeIntervalSince1970: TimeInterval(row.int(9))) : nil)
        }
    }

    func loadDocuments() throws -> [RaphaelGraph.Document] {
        guard FileManager.default.fileExists(atPath: memories.path) else { return [] }
        let passages = try Self.rows(memories, """
            SELECT path, kind, title, source, first_line, last_line, body FROM personal_passages ORDER BY path, first_line
            """) { row in
            (path: row.text(0) ?? "", kind: row.text(1) ?? "", title: row.text(2) ?? "", source: row.text(3) ?? "",
             first: row.int(4), last: row.int(5), body: row.text(6) ?? "")
        }
        var documents: [RaphaelGraph.Document] = []
        for passage in passages {
            if documents.last?.path == passage.path {
                documents[documents.count - 1].text += "\n" + passage.body
                documents[documents.count - 1].lastLine = passage.last
            } else {
                let name = (passage.path as NSString).lastPathComponent
                documents.append(.init(path: passage.path, kind: passage.kind == "Instruction" ? .instruction : .memory,
                                       title: passage.first <= 1 && !passage.title.isEmpty ? passage.title : name,
                                       source: passage.source, firstLine: passage.first, lastLine: passage.last,
                                       text: passage.body))
            }
        }
        return documents
    }

    func loadTouched() throws -> [String: [String]] {
        guard FileManager.default.fileExists(atPath: sessions.path),
              try !Self.rows(sessions, "SELECT 1 FROM sqlite_master WHERE name = 'session_dialogue'", map: { _ in true }).isEmpty
        else { return [:] }
        struct Files: Decodable { let files: [String] }
        let pairs = try Self.rows(sessions, "SELECT session_id, record FROM session_dialogue") { row -> (String, [String])? in
            guard let id = row.text(0), let record = row.text(1),
                  let files = try? JSONDecoder().decode(Files.self, from: Data(record.utf8)).files else { return nil }
            return (id, files)
        }
        return Dictionary(pairs.compactMap { $0 }, uniquingKeysWith: { first, _ in first })
    }

    private struct Row {
        let statement: OpaquePointer
        func text(_ column: Int32) -> String? { sqlite3_column_text(statement, column).map { String(cString: $0) } }
        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
    }

    private static func rows<T>(_ url: URL, _ sql: String, map: (Row) -> T) throws -> [T] {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw RaphaelGraphStoreError(message: "Cannot open \(url.lastPathComponent)")
        }
        sqlite3_busy_timeout(handle, 2000)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw RaphaelGraphStoreError(message: String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        var output: [T] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return output }
            guard step == SQLITE_ROW else { throw RaphaelGraphStoreError(message: String(cString: sqlite3_errmsg(handle))) }
            output.append(map(Row(statement: statement)))
        }
    }
}

struct RaphaelGraphStoreError: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
