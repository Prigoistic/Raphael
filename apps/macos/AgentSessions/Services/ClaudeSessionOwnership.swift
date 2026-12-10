import Foundation

/// Claude Code records each running process's session in `<root>/sessions/<pid>.json`.
enum ClaudeSessionOwnership {
    private struct Record: Decodable {
        let sessionId: String
        let cwd: String
    }

    static func transcript(forPID pid: Int, claudeRoot: String) -> (path: String, sessionID: String)? {
        let root = URL(fileURLWithPath: claudeRoot)
        let recordURL = root.appendingPathComponent("sessions").appendingPathComponent("\(pid).json")
        guard let data = try? Data(contentsOf: recordURL),
              let record = try? JSONDecoder().decode(Record.self, from: data)
        else { return nil }
        let path = root.appendingPathComponent("projects")
            .appendingPathComponent(record.cwd.replacingOccurrences(of: "/", with: "-"))
            .appendingPathComponent("\(record.sessionId).jsonl").path
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return (path, record.sessionId)
    }
}
