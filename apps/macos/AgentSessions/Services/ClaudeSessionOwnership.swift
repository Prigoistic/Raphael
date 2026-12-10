import Foundation

/// Claude Code records each running process's session in `<root>/sessions/<pid>.json`.
enum ClaudeSessionOwnership {
    private struct Record: Decodable {
        let sessionId: String
        let cwd: String
        let name: String?
        let nameSource: String?
    }

    private static func record(forPID pid: Int, claudeRoot: String) -> Record? {
        let url = URL(fileURLWithPath: claudeRoot).appendingPathComponent("sessions/\(pid).json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Record.self, from: data)
    }

    /// The name Claude Code shows for the session; folder-derived placeholders are skipped.
    static func sessionName(forPID pid: Int, claudeRoot: String) -> String? {
        guard let record = record(forPID: pid, claudeRoot: claudeRoot),
              let name = record.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
              record.nameSource != "derived"
        else { return nil }
        let words = name.replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    static func transcript(forPID pid: Int, claudeRoot: String) -> (path: String, sessionID: String)? {
        let root = URL(fileURLWithPath: claudeRoot)
        guard let record = record(forPID: pid, claudeRoot: claudeRoot) else { return nil }
        let path = root.appendingPathComponent("projects")
            .appendingPathComponent(record.cwd.replacingOccurrences(of: "/", with: "-"))
            .appendingPathComponent("\(record.sessionId).jsonl").path
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return (path, record.sessionId)
    }
}
