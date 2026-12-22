import XCTest
@testable import AgentSessions

final class LiveSessionsFeedTests: XCTestCase {
    private func presence(_ source: SessionSource, log: String, root: String) -> CodexActivePresence {
        var p = CodexActivePresence()
        p.source = source
        p.sessionLogPath = log
        p.workspaceRoot = root
        return p
    }

    func testMapsLiveStateAndIdleReasonToFeedState() {
        let working = presence(.claude, log: "/tmp/a.jsonl", root: "/Users/me/starling")
        let waiting = presence(.codex, log: "/tmp/b.jsonl", root: "/Users/me/raphael")
        let stuck = presence(.claude, log: "/tmp/c.jsonl", root: "/Users/me/gpt-rust")
        let key = CodexActiveSessionsModel.presenceKey(for:)
        var snapshot = PresenceSnapshot.empty
        snapshot.presences = [working, waiting, stuck]
        snapshot.liveStateByPresenceKey = [key(working): .activeWorking, key(waiting): .openIdle, key(stuck): .openIdle]
        snapshot.idleReasonByPresenceKey = [key(waiting): .generic, key(stuck): .errorOrStuck]

        let sessions = LiveSessionsFeed.sessions(from: snapshot) { _ in "t" }

        XCTAssertEqual(sessions.map(\.state), [.working, .waiting, .stuck])
        XCTAssertEqual(sessions.map(\.project), ["starling", "raphael", "gpt-rust"])
        XCTAssertEqual(sessions.map(\.source), ["claude", "codex", "claude"])
        XCTAssertEqual(Set(sessions.map(\.id)).count, 3)
    }

    func testPublishesTheTtyWhenItIsKnown() throws {
        var terminal = presence(.claude, log: "/tmp/a.jsonl", root: "/Users/me/starling")
        terminal.tty = "ttys012"
        var snapshot = PresenceSnapshot.empty
        snapshot.presences = [terminal, presence(.codex, log: "/tmp/b.jsonl", root: "/Users/me/raphael")]

        let sessions = LiveSessionsFeed.sessions(from: snapshot) { _ in "t" }

        XCTAssertEqual(sessions.map(\.tty), ["/dev/ttys012", nil])
        let json = try JSONEncoder().encode(sessions[1])
        XCTAssertFalse(String(decoding: json, as: UTF8.self).contains("tty"))
    }

    func testFeedRoundTripsThroughISO8601JSON() throws {
        let feed = LiveSessionsFeed(publisherPID: 42, publishedAt: Date(timeIntervalSince1970: 1_000_000), sessions: [
            .init(id: "claude|log:/tmp/a", source: "claude", title: "Fix notch", project: "starling", state: .working,
                  startedAt: Date(timeIntervalSince1970: 999_000), lastActivityAt: nil, revealURL: nil),
        ])
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(LiveSessionsFeed.self, from: encoder.encode(feed)), feed)
    }
}
