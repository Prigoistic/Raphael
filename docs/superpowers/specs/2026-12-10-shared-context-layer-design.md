# Raphael as a shared context layer

Raphael already indexes agent conversations, memory files and instruction files
for one person to search. This design lets the person's coding agents read the
same index, keeps Raphael cheap enough to leave running, adds a way to hand a
session from one agent to another, and replaces the Map view with a graph of
recorded relationships.

Four parts, built in order B → A → C → D. Each has its own done check.

## Constraints carried from Raphael

- Original evidence stays distinct from generated conclusions. A catch-up pack is
  cited excerpts from recorded sessions, never a model-written summary.
- Anything that leaves Raphael passes `LocalAPIExportPolicy`: denied paths,
  secret patterns, system/developer prompts and reasoning channels are withheld.
- Housekeeping sessions (`session_meta.is_housekeeping = 1`, e.g. Codex
  auto-review histories) are never returned.
- Raphael's databases are opened read-only by every new consumer.
- One implementation per rule: the CLI compiles Raphael's own source files for
  FTS query parsing and the export policy instead of copying them.

## B · Agent access: `raphael` CLI and MCP server

`apps/macos/tools/raphael-cli`, a SwiftPM package with a library target
(`RaphaelContext`) and an executable (`raphael`).

Data sources, all read-only:

| Store | Used for |
| --- | --- |
| `index.db` `session_meta` | session id, agent, title, cwd, repo, times, parent |
| `index.db` `session_search(_fts)` | full-text conversation search and dialogue text |
| `index.db` `session_tool_io` | commands run and files touched |
| `memories.sqlite` `personal_passages`/`personal_fts` | memory and instruction passages with line ranges |
| `live-sessions.json` | agents running now |

Operations (each is both a subcommand and an MCP tool):

| Operation | Result |
| --- | --- |
| `search(query, kind?, agent?, limit?)` | sessions, memories and instructions with id, agent, project, date, snippet |
| `recent_sessions(agent?, project?, limit?)` | newest sessions first |
| `session_context(id, budget?)` | catch-up pack, below |
| `read_source(id)` | a memory/instruction passage with path and line range |
| `related(id)` | graph neighbours from D's edge rules |
| `live_sessions()` | current agent sessions and their state |

Catch-up pack, bounded by a character budget (default 16 000 ≈ 4 000 tokens):
header (agent, model, cwd, repo, start/end, transcript path); the first user
request; later user requests; files touched and commands run (names only);
the last assistant turns, trimmed to fit. Every excerpt is labelled with its
role and source. Text failing the export policy is replaced by a withheld marker.

MCP: JSON-RPC 2.0 over stdio, protocol `2025-06-18`, methods `initialize`,
`tools/list`, `tools/call`, `ping`. The process starts on demand and exits with
its client; no daemon.

`raphael install [--claude] [--codex]` prints the change, then registers
`raphael mcp` with `claude mcp add --scope user` and a `[mcp_servers.raphael]`
table in `~/.codex/config.toml`. `raphael uninstall` reverses both.

Done check: unit tests over a fixture database pass, and a real Claude Code
session using the MCP server answers "catch up on my latest Codex session"
with the correct project and request, cited to the transcript path.

## A · Low-cost Raphael

Profile (2026-12-10, 20 s sample, idle): CPU 5–13 %, dominated by
`CodexActiveSessionsModel.commandBasename` building `URL(fileURLWithPath:)` for
every token of every process line, full tokenising of every `ps` line, repeated
JSON parsing of unchanged transcripts, repeated date-formatter construction, and
`ps`/`lsof` spawned on a fixed 2–15 s timer.

1. Remove waste without changing behaviour: string basename; reject `ps` lines
   lacking an agent needle before tokenising; shared formatters; skip unchanged
   files by size and mtime. Equivalence tests compare old and new results on
   recorded `ps` output.
2. Event-driven scanning: FSEvents on agent session roots and kqueue
   `NOTE_EXIT` on known agent pids trigger one scan, coalesced to ≤ 1/s; a 30 s
   sweep remains. The same signal refreshes the search index.
3. Remove the companion fast-poll hook added for Starling; keep
   `live-sessions.json` plus `app.raphael.liveSessionsChanged` as the adapter.

Done check: idle CPU < 1 % over three 60 s samples with the same live sessions
detected as before.

## C · Share a session with another agent

A "Share with…" action on a conversation (Raphael inspector, Starling agent row)
offering each installed agent. It copies a prompt that names the session id and
asks the agent to call `session_context`, then opens that agent's terminal or app
where Raphael's existing resume launchers support it. Because the receiving agent
pulls through B, no transcript text is pasted. `RepoHandover.md` files written by
the existing `/handover` skill are indexed as instructions so they appear in
catch-up packs. Detailed design follows B.

## D · Graph view

Replaces `PersonalEvidenceMap`. Nodes and edges come only from recorded facts:

| Edge | Source of truth |
| --- | --- |
| session → project | `session_meta.cwd` / `repo` |
| session → parent session | `session_meta.parent_session_id` |
| memory/instruction → project | file path inside the project directory |
| note → note | Markdown links and `[[wikilinks]]` resolved among indexed files |
| session → file | paths in `session_tool_io` (off by default) |

Layout: force-directed (repulsion, spring edges, centring), simulated on a
background task until kinetic energy falls below a threshold, then stopped; no
per-frame work while idle. Rendering in one SwiftUI `Canvas`. Nodes coloured by
kind/agent and sized by degree. Interaction: pan, zoom, drag a node, hover
highlights neighbours, click selects into the existing inspector. Local graph
(current results plus one hop) by default, global graph as a toggle.

The edge rules live in `RaphaelContext` so the app and `related(id)` agree.

Done check: edge-builder unit tests on fixtures; the rendered graph is
inspected with `make preview`, and on the real index with the graph settling
and its simulation stopping.
