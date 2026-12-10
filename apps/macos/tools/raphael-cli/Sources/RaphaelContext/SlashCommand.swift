import Foundation

/// `/raphael <what to continue>`: a user-level command for Claude Code and a custom prompt for Codex.
public enum SlashCommand {
    public static let markdown = """
    ---
    description: Continue a conversation from another agent, using Raphael's index
    argument-hint: <which chat, and what to do next>
    ---
    Bring an earlier agent conversation into this session with the `raphael` MCP tools, then carry on from it.

    Request: $ARGUMENTS

    1. Find the conversation. Call `search` with the distinctive words from the request. If it points at a recent or running chat ("the one I just had in Codex"), also call `recent_sessions` or `live_sessions`. If two results fit equally well, list them with agent, folder and date, and ask which one before going further.
    2. Load it. Call `session_context` with that id and budget 40000. If turns that matter were omitted, call `read_source` for them. If the request spans linked work or handover notes, call `related`.
    3. Write a short handoff before anything else: what was being built, the decisions made, the files touched, where it stopped and what is still open. Name the session id it came from.
    4. Continue as the request asks. Re-read the files the session touched before editing, because they may have changed since. If the session ran in a different folder from this one, say so first.

    Use only what the record shows. If something is missing, say what, instead of guessing.
    """

    static func path(for target: String, home: URL) throws -> URL {
        switch target {
        case "claude": home.appendingPathComponent(".claude/commands/raphael.md")
        case "codex": home.appendingPathComponent(".codex/prompts/raphael.md")
        default: throw ContextError("Unknown agent \(target); use --claude or --codex.")
        }
    }
}
