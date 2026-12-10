import Foundation

enum SessionDialogueBuilder {
    static let maxCharacters = 48_000
    static let maxTurnCharacters = 4_000
    static let openingTurns = 4
    static let maxFiles = 40

    private static let patchFile = try! NSRegularExpression(pattern: #"(?m)^\*\*\* (?:Add|Update|Delete) File: (.+)$"#)
    private static let pathKeys = ["file_path", "path", "notebook_path"]

    static func build(session: Session) -> SessionDialogueRecord {
        let dialogue = session.events.filter { event in
            !event.isDelta && !(event.text ?? "").isEmpty
                && LocalAPIExportPolicy.dialogueAllowed(kind: event.kind.rawValue, role: event.role, rawJSON: event.rawJSON)
        }
        let turns = dialogue.map { event -> SessionDialogueRecord.Turn in
            let text = event.text ?? ""
            let safe = LocalAPIExportPolicy.safeText(text)
            return .init(id: event.id, role: event.kind.rawValue,
                         text: safe ? String(text.prefix(maxTurnCharacters)) : SessionDialogueRecord.withheld,
                         at: event.timestamp)
        }
        let kept = bounded(turns)
        var tools: [String: Int] = [:]
        var files: [String] = []
        var seen = Set<String>()
        for event in session.events where event.kind == .tool_call {
            if let name = event.toolName, !name.isEmpty { tools[name, default: 0] += 1 }
            for path in paths(in: event.toolInput ?? "") where files.count < maxFiles
                && LocalAPIExportPolicy.safePath(path) && seen.insert(path).inserted {
                files.append(path)
            }
        }
        return .init(turns: kept, omittedTurns: turns.count - kept.count, tools: tools, files: files)
    }

    static func bounded(_ turns: [SessionDialogueRecord.Turn]) -> [SessionDialogueRecord.Turn] {
        var remaining = maxCharacters
        let opening = Array(turns.prefix(openingTurns).prefix { turn in
            guard turn.text.count <= remaining else { return false }
            remaining -= turn.text.count
            return true
        })
        var latest: [SessionDialogueRecord.Turn] = []
        for turn in turns.dropFirst(opening.count).reversed() {
            guard turn.text.count <= remaining else { break }
            remaining -= turn.text.count
            latest.append(turn)
        }
        return opening + latest.reversed()
    }

    static func paths(in toolInput: String) -> [String] {
        guard !toolInput.isEmpty else { return [] }
        var found: [String] = []
        if let data = toolInput.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            found += pathKeys.compactMap { object[$0] as? String }
        }
        let range = NSRange(toolInput.startIndex..., in: toolInput)
        for match in patchFile.matches(in: toolInput, range: range) {
            if let r = Range(match.range(at: 1), in: toolInput) {
                found.append(toolInput[r].trimmingCharacters(in: .whitespaces))
            }
        }
        return found.filter { !$0.isEmpty }
    }
}
