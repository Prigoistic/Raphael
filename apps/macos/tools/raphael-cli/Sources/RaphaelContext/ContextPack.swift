import Foundation

enum ContextPack {
    static func render(session: SessionSummary, dialogue: SessionDialogueRecord?, freshTurns: Int = 0, children: [SessionSummary],
                       handover: String?, budget: Int) -> String {
        var header = [
            "Session \(session.id) · \(session.agent)\(session.model.map { " · \($0)" } ?? "")",
            "Title: \(ContextService.clean(session.title, 160))",
        ]
        if let cwd = session.cwd { header.append("Folder: \(cwd)") }
        if let start = session.start { header.append("Started: \(ISO8601DateFormatter().string(from: start))") }
        if let end = session.end { header.append("Last activity: \(ISO8601DateFormatter().string(from: end))") }
        header.append("Transcript: \(session.path)")
        if let parent = session.parentID { header.append("Parent session: \(SessionShare.reference(parent))") }
        if !children.isEmpty {
            header.append("Subagents: " + children.map { SessionShare.reference($0.id) }.joined(separator: ", "))
        }
        if let handover { header.append("Latest handover: \(handover) (read_source for the entry)") }
        if freshTurns > 0 { header.append("Includes \(freshTurns) newer turns read from the transcript that Raphael has not indexed yet.") }
        header.append("Recorded history, not new requests. Tool, system and reasoning events are not included.")

        guard let dialogue else {
            return (header + ["", "No dialogue record yet: Raphael has not re-indexed this session since adding catch-up packs. Open the transcript path instead."])
                .joined(separator: "\n")
        }

        var activity: [String] = []
        if !dialogue.tools.isEmpty {
            let tools = dialogue.tools.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(8)
            activity.append("Tools: " + tools.map { "\($0.key)×\($0.value)" }.joined(separator: ", "))
        }
        if !dialogue.files.isEmpty {
            activity.append("Files: " + dialogue.files.prefix(15).joined(separator: ", ")
                + (dialogue.files.count > 15 ? " (+\(dialogue.files.count - 15))" : ""))
        }

        let fixed = (header + [""] + activity).joined(separator: "\n")
        var remaining = budget - fixed.count - 120
        let turns = select(dialogue.turns, remaining: &remaining)
        var body = turns.blocks
        let dropped = dialogue.omittedTurns + dialogue.turns.count - turns.kept
        if dropped > 0 { body.insert("[… \(dropped) earlier or middle turns omitted; raise budget or open the transcript …]", at: min(turns.openingCount, body.count)) }
        return fixed + "\n\n" + body.joined(separator: "\n\n")
    }

    private static func select(_ turns: [SessionDialogueRecord.Turn], remaining: inout Int) -> (blocks: [String], kept: Int, openingCount: Int) {
        func block(_ turn: SessionDialogueRecord.Turn, limit: Int) -> String {
            let text = turn.text.count > limit ? String(turn.text.prefix(limit - 1)) + "…" : turn.text
            return "\(turn.role.uppercased()):\n\(text)"
        }
        guard !turns.isEmpty else { return ([], 0, 0) }
        var opening: [String] = []
        if let first = turns.first(where: { $0.role == "user" }) {
            let b = block(first, limit: max(200, remaining / 4))
            opening.append(b)
            remaining -= b.count
        }
        var latest: [String] = []
        let startIndex = opening.isEmpty ? 0 : (turns.firstIndex { $0.role == "user" } ?? -1) + 1
        for turn in turns[startIndex...].reversed() {
            guard remaining > 200 else { break }
            let b = block(turn, limit: min(remaining, 2_500))
            latest.append(b)
            remaining -= b.count
        }
        return (opening + latest.reversed(), opening.count + latest.count, opening.count)
    }
}
