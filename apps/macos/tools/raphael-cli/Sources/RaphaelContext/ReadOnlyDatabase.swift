import Foundation
import SQLite3

enum DatabaseError: Error, CustomStringConvertible {
    case open(String, String)
    case query(String)

    var description: String {
        switch self {
        case .open(let path, let message): "Cannot open \(path): \(message)"
        case .query(let message): "Query failed: \(message)"
        }
    }
}

final class ReadOnlyDatabase {
    struct Row {
        fileprivate let statement: OpaquePointer

        func string(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        func int(_ column: Int32) -> Int64? {
            sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : sqlite3_column_int64(statement, column)
        }
        func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
    }

    private let handle: OpaquePointer
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL) throws {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unavailable"
            sqlite3_close(handle)
            throw DatabaseError.open(url.path, message)
        }
        sqlite3_busy_timeout(handle, 2000)
        self.handle = handle
    }

    deinit { sqlite3_close(handle) }

    func rows<T>(_ sql: String, _ bindings: [Any?] = [], map: (Row) -> T?) throws -> [T] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DatabaseError.query(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in bindings.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case let text as String: sqlite3_bind_text(statement, index, text, -1, transient)
            case let number as Int: sqlite3_bind_int64(statement, index, Int64(number))
            case let number as Int64: sqlite3_bind_int64(statement, index, number)
            default: sqlite3_bind_null(statement, index)
            }
        }
        var output: [T] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw DatabaseError.query(String(cString: sqlite3_errmsg(handle))) }
            if let value = map(Row(statement: statement)) { output.append(value) }
        }
        return output
    }

    func hasTable(_ name: String) -> Bool {
        (try? rows("SELECT 1 FROM sqlite_master WHERE name = ?", [name]) { _ in true })?.isEmpty == false
    }
}
