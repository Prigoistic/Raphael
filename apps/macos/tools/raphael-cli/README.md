# raphael

Read-only access to Raphael's index for you and your agents.

The [Homebrew install](../../../../README.md#install) includes the CLI. Open the Mac app to index local sessions.

    raphael setup                   # configure installed Claude Code and Codex CLIs
    raphael setup --dry-run         # preview without changing your files
    raphael setup --claude          # Claude Code only
    raphael setup --codex           # Codex only
    raphael recent                  # check the index after opening the app

Restart the selected agents. Setup exposes read-only local search to those agents. Retrieved text may reach their providers. Setup preserves existing MCP entries and custom instructions. The old `install` alias remains available.

For a source build with Swift 6, use the following from this directory. The install script replaces `~/.local/bin/raphael`. To build a Homebrew archive, pass the absolute paths of the released app and a new zip file to `./scripts/build-homebrew.sh`.

    ./scripts/install.sh            # build, copy to ~/.local/bin and register detected agents
    ./scripts/install.sh --claude   # one agent only
    raphael uninstall               # remove the registrations and the /raphael command
    ./scripts/test.sh

Install also adds a way to pick up an earlier conversation in another agent: it finds the
conversation, loads its context and continues it here.

- Claude Code: `/raphael …` (`~/.claude/commands/raphael.md`)
- Codex: `$raphael …` or plain "continue my Claude chat about …" (`~/.codex/skills/raphael/SKILL.md`),
  and `/prompts:raphael …` (`~/.codex/prompts/raphael.md`)

    /raphael continue the codex chat about the feed parser and finish the importer fix

Context packs end with the session's newest turns read straight from its transcript, so a
chat is current even when the Raphael app has not re-indexed it. The MCP tools are marked
read-only, so agents that honour tool hints do not ask before each call.

| Command | MCP tool | Returns |
| --- | --- | --- |
| `raphael search <query>` | `search` | one line per session, memory or instruction hit |
| `raphael recent` | `recent_sessions` | newest sessions |
| `raphael context <id>` | `session_context` | catch-up pack within `--budget` characters |
| `raphael source <path:line>` | `read_source` | one memory or instruction passage |
| `raphael related <id> [--files]` | `related` | one line per graph neighbour: kind, id, title, relation |
| `raphael live` | `live_sessions` | agents running now, while Raphael publishes them |

`raphael search <query> --json` prints one JSON array instead of text, for apps
such as Starling:

    [{"kind":"conversation","id":"<full session id>","title":"…","snippet":"…",
      "agent":"codex","project":"/path/to/folder","date":"2026-12-10T09:00:00Z",
      "open":"raphael://session/<full session id>"},
     {"kind":"memory","id":"/path/CLAUDE.md:12","title":"…","snippet":"…",
      "date":"…","open":"raphael://source?path=/path/CLAUDE.md&line=12"}]

`kind` is `conversation`, `memory` or `instruction`; `agent`, `project` and `date`
(ISO 8601) appear only when known. `open` is the URL that shows the hit in Raphael,
so clients never build URLs. Raphael also opens `raphael://search?q=<query>`.
`RaphaelLink` builds and parses all three, and `make check-links` pins them.

Catch-up packs need the `session_dialogue` record that Raphael writes during
search ingest. When the session's folder has an indexed `RepoHandover.md`, the
pack names its newest entry for `read_source`.

"Share with" in Raphael and Starling copies a prompt built by
`SessionShare.prompt` (Starling: `AgentShare.prompt`, pinned to the same text by
both test suites) that names an `s:` id and asks the agent to call `session_context`. Design: `docs/superpowers/specs/2026-12-10-shared-context-layer-design.md`.
