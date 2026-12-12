import Foundation

/// `/raphael <what to continue>` for Claude Code and Codex, plus a Codex skill for `$raphael` and plain requests.
public enum SlashCommand {
    static let steps = """
    1. Find the conversation in at most two calls. Call `search` once with the distinctive words from the request, `kind: "conversations"` and `limit: 5`; pass `agent` if the request names one. If the request points at something recent or running ("the chat I just had in Codex"), call `recent_sessions` with `limit: 8` instead. Pick the best fit and move on; do not keep rephrasing the search. Ask the user only if two results fit equally well, listing agent, folder and date.
    2. Load it with one `session_context` call: that id, budget 40000. Its latest turns are read from the transcript itself, so they are current even if Raphael has not indexed them. Call `read_source` only for an omitted turn the request depends on, and `related` only if the request is about linked sessions or notes.
    3. Write a short handoff before anything else: what was being built, the decisions made, the files touched, where it stopped and what is still open. Name the session id it came from.
    4. Continue as the request asks. Re-read the files the session touched before editing, because they may have changed since. If the session ran in a different folder from this one, say so first.

    Use only what the record shows. If something is missing, say what, instead of guessing.
    """

    static let command = """
    ---
    description: Continue a conversation from another agent, using Raphael's index
    argument-hint: <which chat, and what to do next>
    ---
    Bring an earlier agent conversation into this session with the `raphael` MCP tools, then carry on from it.

    Request: $ARGUMENTS

    \(steps)
    """

    static let skill = """
    ---
    name: raphael
    description: Use when the user types $raphael or /raphael, or asks to continue, pick up, hand over or catch up on a conversation they had with another coding agent (Claude Code, Codex, Cursor). Loads that conversation from Raphael's local index through the raphael MCP tools.
    ---
    Bring an earlier agent conversation into this session with the `raphael` MCP tools, then carry on from it as the user asked.

    \(steps)
    """

    static func files(for target: String, home: URL) throws -> [(url: URL, text: String)] {
        switch target {
        case "claude": [(home.appendingPathComponent(".claude/commands/raphael.md"), command)]
        case "codex": [(home.appendingPathComponent(".codex/prompts/raphael.md"), command),
                       (home.appendingPathComponent(".codex/skills/raphael/SKILL.md"), skill)]
        default: throw ContextError("Unknown agent \(target); use --claude or --codex.")
        }
    }
}
