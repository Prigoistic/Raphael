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
- Source files remain read-only; derived memory indexes are separate from provider-owned stores.

Memory and conversation results are separate retrieval populations. No calibrated
hybrid ranking, generated answer, semantic graph edge, or automatic decision approval
is implemented. Every current map connection means source membership. Timeline
dates reflect recorded modification/activity, not inferred decision times.

## Limits

Memory files are bounded at 2 MiB; discovery has traversal limits and reports
unavailable sources. Missing roots retain cached passages with notices. Conversation
previews are bounded; full history uses the inherited transcript viewer. Some
Cursor Desktop storage families are still unsupported.

Future extraction should represent proposals, user-approved decisions, rejected
approaches, and supersession explicitly, with source/event provenance. It must not
treat an assistant suggestion as a user decision or a historical test result as
proof about the current checkout.
