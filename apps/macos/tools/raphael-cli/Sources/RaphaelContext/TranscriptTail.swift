import Foundation

enum TranscriptTail {
    static let maxBytes = 8 << 20
    private static let reminder = try! NSRegularExpression(pattern: #"(?s)<system-reminder>.*?</system-reminder>"#)
    private static let wrappers = ["<environment_context", "<user_instructions", "<permissions", "<command-", "<local-command-"]

    static func turns(at path: String, agent: String, after cutoff: Date?) -> [SessionDialogueRecord.Turn] {
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: start)
        guard let data = try? handle.readToEnd(), var text = String(data: data, encoding: .utf8) else { return [] }
        if start > 0, let newline = text.firstIndex(of: "\n") { text = String(text[text.index(after: newline)...]) }
        let parse: ([String: Any]) -> (String, String, String?)? = agent == "codex" ? codex : claude
        let dates = ISO8601DateFormatter()
        dates.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plainDates = ISO8601DateFormatter()
        return text.split(separator: "\n").compactMap { line -> SessionDialogueRecord.Turn? in
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
                  let (role, raw, id) = parse(object) else { return nil }
            let stamp = object["timestamp"] as? String
            let at = stamp.flatMap { dates.date(from: $0) ?? plainDates.date(from: $0) }
            if let cutoff, let at, at <= cutoff { return nil }
            let cleaned = reminder.stringByReplacingMatches(in: raw, range: NSRange(raw.startIndex..., in: raw), withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, !wrappers.contains(where: cleaned.hasPrefix) else { return nil }
            let safe = LocalAPIExportPolicy.safeText(cleaned)
            return .init(id: id ?? stamp ?? UUID().uuidString, role: role,
                         text: safe ? String(cleaned.prefix(SessionDialogueRecord.maxTurnCharacters)) : SessionDialogueRecord.withheld,
                         at: at)
        }
    }

    private static func claude(_ object: [String: Any]) -> (String, String, String?)? {
        guard let role = object["type"] as? String, ["user", "assistant"].contains(role),
              object["isMeta"] as? Bool != true, object["isSidechain"] as? Bool != true,
              let message = object["message"] as? [String: Any] else { return nil }
        let text: String
        if let plain = message["content"] as? String {
            text = plain
        } else if let blocks = message["content"] as? [[String: Any]] {
            text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
        } else {
            return nil
        }
        return (role, text, object["uuid"] as? String)
    }

    private static func codex(_ object: [String: Any]) -> (String, String, String?)? {
        guard object["type"] as? String == "response_item", let payload = object["payload"] as? [String: Any],
              payload["type"] as? String == "message", let role = payload["role"] as? String, ["user", "assistant"].contains(role),
              let content = payload["content"] as? [[String: Any]] else { return nil }
        let text = content.filter { ["input_text", "output_text"].contains($0["type"] as? String ?? "") }
            .compactMap { $0["text"] as? String }.joined(separator: "\n")
        return (role, text, payload["id"] as? String)
    }
}
