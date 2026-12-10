# raphael

Read-only access to Raphael's index for you and your agents.

    ./scripts/install.sh            # build, copy to ~/.local/bin, register with Claude Code and Codex
    ./scripts/install.sh --claude   # one agent only
    raphael uninstall               # remove the registrations and the /raphael command
    ./scripts/test.sh

Install also adds a `/raphael` command (`~/.claude/commands/raphael.md` for Claude Code,
`~/.codex/prompts/raphael.md` for Codex) that finds an earlier conversation, loads its
context and continues it here:

    /raphael continue the codex chat about the feed parser and finish the importer fix

| Command | MCP tool | Returns |
| --- | --- | --- |
| `raphael search <query>` | `search` | one line per session, memory or instruction hit |
| `raphael recent` | `recent_sessions` | newest sessions |
| `raphael context <id>` | `session_context` | catch-up pack within `--budget` characters |
| `raphael source <path:line>` | `read_source` | one memory or instruction passage |
| `raphael related <id> [--files]` | `related` | one line per graph neighbour: kind, id, title, relation |
| `raphael live` | `live_sessions` | agents running now, while Raphael publishes them |

Catch-up packs need the `session_dialogue` record that Raphael writes during
search ingest. When the session's folder has an indexed `RepoHandover.md`, the
pack names its newest entry for `read_source`.

"Share with" in Raphael and Starling copies a prompt built by
`SessionShare.prompt` (Starling: `AgentShare.prompt`, pinned to the same text by
both test suites) that names an `s:` id and asks the agent to call `session_context`. Design: `docs/superpowers/specs/2026-12-10-shared-context-layer-design.md`.
