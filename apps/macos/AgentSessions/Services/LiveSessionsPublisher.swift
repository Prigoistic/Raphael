import Foundation
import SQLite3

struct LiveSessionsFeed: Codable, Equatable, Sendable {
    struct Session: Codable, Equatable, Sendable {
        enum State: String, Codable, Sendable {
            case working, waiting, stuck
        }

        var id: String
        var sessionID: String?
        var source: String
        var title: String
        var project: String?
        var cwd: String?
        var tty: String?
        var state: State
        var startedAt: Date?
        var lastActivityAt: Date?
        var revealURL: String?
    }

    var schemaVersion = 1
    var publisherPID: Int32
    var publishedAt: Date
    var sessions: [Session]

    static func sessions(from snapshot: PresenceSnapshot, sessionID: (CodexActivePresence) -> String? = { _ in nil },
                         title: (CodexActivePresence) -> String) -> [Session] {
        snapshot.presences.map { presence in
            let key = CodexActiveSessionsModel.presenceKey(for: presence)
            let state: Session.State = switch (snapshot.liveStateByPresenceKey[key], snapshot.idleReasonByPresenceKey[key]) {
            case (.activeWorking?, _): .working
            case (_, .errorOrStuck?): .stuck
            default: .waiting
            }
            return Session(
                id: key,
                sessionID: sessionID(presence),
                source: presence.source.rawValue,
                title: title(presence),
                project: presence.workspaceRoot.map { URL(fileURLWithPath: $0).lastPathComponent },
                cwd: presence.workspaceRoot,
                tty: CodexActiveSessionsModel.normalizedTTY(presence.tty),
                state: state,
                startedAt: presence.startedAt,
                lastActivityAt: snapshot.lastActivityByPresenceKey[key] ?? presence.lastSeenAt,
                revealURL: presence.revealURL?.absoluteString
            )
        }
    }
}

/// Publishes live agent sessions for local companions such as Starling:
/// `~/Library/Application Support/Raphael/live-sessions.json` plus the
/// distributed notification `app.raphael.liveSessionsChanged`.
@MainActor
final class LiveSessionsPublisher {
    nonisolated static let changedNotification = Notification.Name("app.raphael.liveSessionsChanged")

    private let url: URL
    private let queue = DispatchQueue(label: "raphael.live-sessions", qos: .utility)
    private nonisolated(unsafe) var titleCache: [String: String] = [:]
    private nonisolated(unsafe) var sessionIDCache: [String: String] = [:]
    private nonisolated(unsafe) var sessionIDMisses: [String: Date] = [:]
    private let indexURL: URL
    private nonisolated(unsafe) var lastPublished: [LiveSessionsFeed.Session]?

    init(url: URL = LiveSessionsPublisher.defaultURL()) {
        self.url = url
        indexURL = url.deletingLastPathComponent().appendingPathComponent("index.db")
    }

    nonisolated static func defaultURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Raphael/live-sessions.json")
    }

    func publish(_ snapshot: PresenceSnapshot) {
        queue.async { [self] in
            let sessions = LiveSessionsFeed.sessions(from: snapshot, sessionID: cachedSessionID, title: cachedTitle)
            guard sessions != lastPublished else { return }
            lastPublished = sessions
            write(LiveSessionsFeed(publisherPID: getpid(), publishedAt: Date(), sessions: sessions))
        }
    }

    private nonisolated func cachedTitle(_ presence: CodexActivePresence) -> String {
        if presence.source == .claude, let pid = presence.pid,
           let name = ClaudeSessionOwnership.sessionName(forPID: pid, claudeRoot: NSHomeDirectory() + "/.claude") {
            return name
        }
        if let log = presence.sessionLogPath, presence.source == .claude {
            if let title = titleCache[log] { return title }
            let title = ClaudeRunwayRecentSessionScanner.title(forLogAt: URL(fileURLWithPath: log))
            titleCache[log] = title
            return title
        }
        if let tab = presence.terminal?.tabTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !tab.isEmpty { return tab }
        if let root = presence.workspaceRoot, !root.isEmpty { return URL(fileURLWithPath: root).lastPathComponent }
        return presence.source.rawValue.capitalized
    }

    private nonisolated func cachedSessionID(_ presence: CodexActivePresence) -> String? {
        guard let log = presence.sessionLogPath, !log.isEmpty else { return nil }
        if let id = sessionIDCache[log] { return id }
        if let missed = sessionIDMisses[log], Date().timeIntervalSince(missed) < 30 { return nil }
        guard let id = Self.indexedSessionID(transcript: log, index: indexURL) else {
            sessionIDMisses[log] = Date()
            return nil
        }
        sessionIDMisses[log] = nil
        sessionIDCache[log] = id
        return id
    }

    nonisolated static func indexedSessionID(transcript: String, index: URL) -> String? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(index.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, "SELECT session_id FROM session_meta WHERE path = ? AND is_housekeeping = 0 LIMIT 1", -1, &statement, nil) == SQLITE_OK,
              sqlite3_bind_text(statement, 1, transcript, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return sqlite3_column_text(statement, 0).map { String(cString: $0) }
    }

    private nonisolated func write(_ feed: LiveSessionsFeed) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(feed).write(to: url, options: .atomic)
        } catch {
            return
        }
        DistributedNotificationCenter.default().postNotificationName(Self.changedNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }
}
