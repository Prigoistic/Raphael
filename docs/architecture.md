# Architecture

Raphael keeps original evidence distinct from search records and future generated memory.

```mermaid
flowchart LR
  C[Agent conversations] --> P[Existing provider adapters and parsers]
  P --> S[Session search coordinator]
  M[Memory, instructions, selected notes] --> I[PersonalMemoryIndex: SQLite FTS5]
  S --> U[Raphael search workspace]
  I --> U
  U --> E[Original evidence inspector]
  U --> V[Results, source map, modification timeline]
  E --> X[Cited context packet]
```

## Current boundaries

- `PersonalMemoryIndex.swift` discovers supported files within configured roots,
  creates bounded section passages, preserves line ranges, and indexes them locally.
- `PersonalSearchView.swift` owns presentation, filters, source management, and source previews.
- `PersonalSearchWindow.swift` connects the UI to inherited provider/session search and navigation.
- One `PersonalSearchView` owns the query, type/source filters, and selection.
  Conversations is a type filter alongside memory and instructions. Every readable
  conversation uses `TranscriptHostView` in that same inspector, including under
  Everything; provider reload capabilities hydrate lightweight selections.
- `RaphaelLink` builds and parses the `raphael://` URLs (`session/<id>`,
  `source?path=&line=`, `search?q=`). The `raphael` CLI prints them in
  `search --json`; the app delegate routes them into the same workspace through
  `CockpitNavigationBridge` or `PersonalSearchLibrary`. Raphael draws nothing in the
  notch: Starling owns the notch and calls `raphael search --json`.
- Source files remain read-only; derived memory indexes are separate from provider-owned stores.

Memory and conversation results are separate retrieval populations. No calibrated
hybrid ranking, generated answer, semantic graph edge, or automatic decision approval
is implemented. Every current map connection means source membership. Timeline
dates reflect recorded modification/activity, not inferred decision times.

## File memory retrieval

`PersonalMemoryIndex` is an actor around a separate, rebuildable SQLite database.
It discovers accepted files in configured roots, splits content into bounded
passages, and stores titles, text, paths, line ranges, kind, source, and recorded
modification time. The FTS5 table uses the `unicode61` tokenizer with diacritic
normalization.

Queries are bound parameters. File-search input is converted to literal FTS terms:
ordinary words use AND and prefix matching, while quoted phrases retain phrase
intent. Up to 32 terms are used. Results use BM25 with title/body/path weights of
5.0/1.0/0.3, then deterministic path/line tie-breaking. The default result limit is
100 and the maximum is 200; an empty query returns recently modified passages.
These are implementation settings, not evidence that ranking is optimal.

Refresh compares file identity/size/timestamps and reindexes changed files inside
root transactions. Unchanged files are skipped. Removing a root purges its derived
index entries without changing originals. Incomplete or unavailable roots retain
cached passages and surface notices. There is no general filesystem watcher for
all memory roots yet; the UI provides refresh.

## Conversation retrieval and relationships

`PersonalSearchWindow` connects `SearchCoordinator` and `SearchSessionStore` to the
existing provider adapters. A fast conversation index can fall back to direct-file
search when unavailable. Provider reload capabilities load a selected transcript
into the shared inspector; focused conversation monitoring is distinct from
refreshing every memory root.

The UI joins the result populations for filtering and presentation, not through a
calibrated common relevance score. A map edge means “record belongs to source.”
The timeline uses recorded activity or modification, not inferred causal or decision
times. No embedding service, LLM synthesis, metacognitive memory engine, or semantic
graph is used by this personal-search implementation. See the
[roadmap](roadmap.md) for proposed retrieval evaluation and reviewed memory work.

## Optional browser connection

`LocalAPIController` owns an opt-in `NWListener` bound to `127.0.0.1`. Settings
persists explicit root/kind or provider/project grants; no listener starts at launch.
`LocalAPIService` authenticates browser requests and issues signed, expiring
sessions and opaque passage capabilities. A caller must choose allowed scopes on
each nonempty query. A tunnel's exact HTTPS origin must be configured separately.

`LocalAPIRetrieval` reuses `PersonalMemoryIndex` and the provider search composition
without mutating the main workspace query. A fresh filtered file index
excludes rejected content before search; conversation candidates are project-scoped, or bounded to an explicitly selected Cursor/Grok
provider root, before using the coordinator, then checked against eligible dialogue. System/tool
payloads and reasoning channels are not exported. Settings changes stop access and
invalidate sessions. This optional network boundary is documented in
[Instinct setup](instinct.md), including the limits of deterministic secret checks.

## Agent access

`apps/macos/tools/raphael-cli` builds `raphael`, a read-only reader of the
session index and memory database for local agents. It compiles Raphael's own
`PersonalMemoryIndex`, `LocalAPIExportPolicy` and `SessionDialogueRecord` sources
instead of copying them. `raphael mcp` serves `search`, `recent_sessions`,
`session_context`, `read_source`, `related` and `live_sessions` over stdio; the process lives
only as long as its agent.

Homebrew links the standalone CLI alongside the app. Only an explicit
`raphael setup` or `raphael install` registers the server and writes the
embedded command and skill for detected agent CLIs. Registration keeps the
stable Homebrew link across package upgrades.

Search ingest writes `session_dialogue`: user and assistant turns that pass
`dialogueAllowed`, with unsafe turns replaced by a withheld marker, plus tool
counts and touched file paths. A trigger deletes a dialogue row whenever its
`session_search` row is deleted. Catch-up packs are cited excerpts of that record
within a character budget; nothing is generated or summarised.

"Share with" hands a session to another agent without pasting its text.
`SessionShare.prompt` names the session's `s:` id and asks the receiver to call
`session_context`; the search inspector copies it and opens Claude Code or Codex
through `AgentTerminalLauncher` with the resume terminal preference. The live
feed (`live-sessions.json`) carries each running session's indexed id, resolved
from `session_meta` by transcript path, and its folder, so Starling builds the
same prompt; both test suites pin its text. `RepoHandover.md` files written by
`/handover` are instruction sources: the search window indexes the one in each
folder its sessions ran in, and catch-up packs name the newest entry.

## Local activity and account boundary

Local process/presence detection supplies the activity panel and the live
feed. `PresenceEngine` scans when `PresenceChangeWatcher` reports a change: an
FSEvents stream on the registry and agent session roots, and a process-exit
source for each live agent pid. A new top-level transcript or an exit also
lifts the process-probe throttle. Scans are at least 1 s apart; a scheduled
sweep runs every 2 s only while the app is frontmost with a live view, and
every 30 s otherwise. Process-backed rows are kept between probes so the feed
does not drop them.

File search and saved-transcript parsing require no provider account. Raphael does not activate
the inherited Codex/Claude usage models or automatically poll Claude cloud sessions.
Quota authentication controls and onboarding promos are outside the active UI.
Source files, source roots, and installed agent credentials are preserved.

## Limits

Memory files are bounded at 2 MiB; discovery has traversal limits and reports
unavailable sources. Missing roots retain cached passages with notices. Conversation
previews are bounded; full history uses the inherited transcript viewer. Some
Cursor Desktop storage families are still unsupported.

Future extraction should represent proposals, user-approved decisions, rejected
approaches, and supersession explicitly, with source/event provenance. It must not
treat an assistant suggestion as a user decision or a historical test result as
proof about the current checkout.
