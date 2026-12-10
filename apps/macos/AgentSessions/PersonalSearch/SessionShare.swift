import Foundation

/// The hand-off prompt names a session; the receiving agent pulls it through
/// Raphael's `session_context` tool, so no transcript text is pasted.
/// Starling builds the same text and pins it in its tests.
enum SessionShare {
    static let tool = "session_context"
    static let idLength = 12

    static func reference(_ sessionID: String) -> String {
        "s:" + sessionID.prefix(idLength)
    }

    static func prompt(sessionID: String) -> String {
        let id = reference(sessionID)
        return "Continue from another agent's session recorded in Raphael. Call the raphael MCP tool \(tool) with id \"\(id)\" (if the tool is unavailable, run `raphael context \(id)`). Summarise where that session stands, then wait for my instructions."
    }

    enum Target: String, CaseIterable, Identifiable, Sendable {
        case claude, codex

        var id: String { rawValue }

        var name: String {
            switch self {
            case .claude: "Claude Code"
            case .codex: "Codex"
            }
        }
    }
}
