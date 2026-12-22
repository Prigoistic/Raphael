# Roadmap

This app is finished at 0.1.0. What follows is the plan as it stood; none of it will
be added here. Work continues in Raphael v2.

The current engine is local keyword retrieval: SQLite FTS5 for file passages
and the existing provider search pipeline for conversations. One workspace,
citations, source-membership maps, recorded-activity timelines, and `raphael://`
links for other apps are implemented. The returning-arch website and fictional product preview
are deployed. The work below is planned, not a claim of current capability.

## First: qualify the native integration

- Run the full app build and both XCTest bundles in Raphael CI.
- Exercise conversation search, preview cancellation, source enablement, and navigation with the transcript window closed.
- Preserve a source-coverage inventory, including supported, skipped, and unsupported storage families.

## Retrieval quality

- Build 30–50 real, judged questions with known source evidence.
- Compare keyword retrieval with local semantic and hybrid retrieval.
- Measure correct-source recall, result quality, latency, and confusion between proposals and accepted decisions.
- Apply exact project scope and noise exclusions to all result types, previews, and future agent tools.

## Memory and continuity

- Extract reviewable candidate decisions, rejected approaches, and unresolved questions.
- Preserve provenance and explicit supersession; expose uncertainty rather than inventing current truth.
- Evaluate local CLI/MCP access after retrieval qualification. Optional scoped browser access for Instinct is implemented separately; see [connection setup](instinct.md).
- Investigate Cursor state.vscdb formats and prove joins/deduplication before adding an importer.

## Efficiency and maintenance

- Add debounced filesystem watching and measure indexing/query behavior on larger corpora.
- Evaluate caching and ranking limits against measured workloads.
- Centralize app identity and legacy integration configuration after native qualification.
- Replace inherited product/onboarding/release assumptions as Raphael becomes an independent application.
