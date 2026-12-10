import Foundation

@main struct AgentCommandLineChecks {
    static let needleSets = [["codex"], ["claude", "claude-code"], ["opencode"], ["agy", "antigravity"]]

    static func expectedBits(_ command: String) -> String {
        needleSets.map { AgentCommandLine.containsNeedle(command, needles: $0) ? "1" : "0" }.joined()
            + (AgentCommandLine.isAppBundleExecutable(command) ? "1" : "0")
    }

    static func ownershipFailures() -> [String] {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("claude-ownership-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let project = root.appendingPathComponent("projects/-Users-u")
        try? fm.createDirectory(at: project, withIntermediateDirectories: true)
        try? fm.createDirectory(at: root.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        for (pid, session, name) in [(11, "aaa", #""name":"decode-post-copy","nameSource":"auto","#), (22, "bbb", #""name":"u-a2","nameSource":"derived","#), (33, "missing", "")] {
            try? #"{"pid":\#(pid),"sessionId":"\#(session)",\#(name)"cwd":"/Users/u","status":"idle"}"#
                .write(to: root.appendingPathComponent("sessions/\(pid).json"), atomically: true, encoding: .utf8)
        }
        for session in ["aaa", "bbb", "newest"] {
            fm.createFile(atPath: project.appendingPathComponent("\(session).jsonl").path, contents: Data())
        }
        var failures: [String] = []
        let expected: [Int: String?] = [11: "aaa", 22: "bbb", 33: nil, 44: nil]
        for (pid, session) in expected {
            let found = ClaudeSessionOwnership.transcript(forPID: pid, claudeRoot: root.path)
            if found?.sessionID != session { failures.append("pid \(pid) owns \(found?.sessionID ?? "nothing"), expected \(session ?? "nothing")") }
            if let found, found.path != project.appendingPathComponent("\(session!).jsonl").path {
                failures.append("pid \(pid) resolved to \(found.path)")
            }
        }
        for (pid, name) in [(11, "Decode post copy"), (22, nil), (33, nil), (44, nil)] as [(Int, String?)] {
            let found = ClaudeSessionOwnership.sessionName(forPID: pid, claudeRoot: root.path)
            if found != name { failures.append("pid \(pid) named \(found ?? "nothing"), expected \(name ?? "nothing")") }
        }
        return failures
    }

    static func main() throws {
        let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
        var failures: [String] = []
        var lines = 0
        for line in try String(contentsOf: fixture, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            lines += 1
            let actual = expectedBits(parts[1])
            if actual != parts[0] { failures.append("expected \(parts[0]) got \(actual): \(parts[1])") }
        }

        FileManager.default.changeCurrentDirectoryPath("/")
        let tokens = [
            "claude", "/usr/local/bin/codex", "/usr/local/bin/codex/", "\"/opt/My Tools/opencode\"", "'agy'",
            "/Applications/Claude.app/Contents/MacOS/Claude", "./claude", "../bin/claude", "/opt/x/../claude",
            "/opt/claude/..", "claude/.", "a//b", "/..", "/", "//", "~", "~/bin/claude", "C:L/AUDE", "Ü/ÄB",
            "/a/.", "/a/../b", "a/b/..", "x/./", "a/../b", "cl\\aude", "%2Fclaude", "file:///x/codex", "--flag=/a/b", "-c",
        ]
        for token in tokens {
            let reference = URL(fileURLWithPath: token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
                .lastPathComponent.lowercased()
            let actual = AgentCommandLine.basename(token)
            if actual != reference { failures.append("basename(\(token)) = \(actual), URL gives \(reference)") }
        }
        let relativeToCWD = [".", "..", "", "a/..", "\"\""]
        for token in relativeToCWD where !AgentCommandLine.basename(token).isEmpty {
            failures.append("basename(\(token)) must not depend on the working directory")
        }

        let infrastructure = [
            "/Users/u/.local/bin/claude daemon run --first-version=2.1.340 --json-path /Users/u/.claude/daemon.json",
            "claude bg-pty-host --bg-pty-host /tmp/cc-daemon-501/x/spare/a.pty.sock 200 50 -- /Users/u/.local/share/claude/versions/2.1.341 --bg-spare /tmp/cc-daemon-501/x/spare/a.claim.sock",
            "claude bg-spare --bg-spare /tmp/cc-daemon-501/x/spare/a.claim.sock",
        ]
        let sessions = ["claude", "claude --resume abc", "claude -p \"start the daemon run\"", "/usr/local/bin/claude daemon-notes.md", "codex daemon run"]
        for command in infrastructure where !AgentCommandLine.isClaudeInfrastructure(command) {
            failures.append("Claude daemon process counted as a session: \(command)")
        }
        for command in sessions where AgentCommandLine.isClaudeInfrastructure(command) {
            failures.append("session dropped as Claude daemon infrastructure: \(command)")
        }

        failures += ownershipFailures()

        guard failures.isEmpty else {
            failures.forEach { print("FAIL", $0) }
            print("Agent command line: \(failures.count) mismatches against recorded matcher results")
            exit(1)
        }
        print("Agent command line: \(lines) recorded ps shapes, \(tokens.count + relativeToCWD.count) basename cases and Claude session ownership match")
    }
}
