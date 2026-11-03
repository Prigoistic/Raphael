# Roadmap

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
- Add scoped local CLI/MCP access and bounded context packets after retrieval qualification.
- Investigate Cursor state.vscdb formats and prove joins/deduplication before adding an importer.

## Efficiency and maintenance

- Add debounced filesystem watching and measure indexing/query behavior on larger corpora.
- Evaluate caching and ranking limits against measured workloads.
- Centralize app identity and legacy integration configuration after native qualification.
- Replace inherited product/onboarding/release assumptions as Raphael becomes an independent application.
