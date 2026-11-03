# Personal Search fork: review and implementation

Reviewed on 2026-11-03 against upstream `df9c05e7b69791b7a01b2d6632c73e1d3d64c6fe`.
Fork: https://github.com/Prigoistic/agent-sessions

## Assessment

Agent Sessions is a good base for a native Mac personal-search product. Its existing
provider adapters, transcript parsers, incremental search ingest, SQLite search,
and navigation are worth retaining. It does not by itself provide a unified memory
agent, semantic recall, or a graph of supported research decisions.

| Area | Verified evidence | Implication |
| --- | --- | --- |
| License | Root `LICENSE`, MIT, copyright Alexander Malakhov | Preserve attribution and license in the fork. |
| Maintenance | Upstream HEAD dated 2026-11-02; [main CI passed](https://github.com/jazzyalex/agent-sessions/actions/runs/41514442949) at the reviewed commit | A maintained starting point; this result does not qualify our modified tree. |
| Provider architecture | `AgentSessions/Services/SessionProviderCatalog.swift:40`; `SourceRuntime` adapters above it | Reuse provider discovery and parsing instead of writing duplicate transcript importers. |
| Incremental ingest | `AgentSessions/Search/SearchIngestService.swift:3` and its `FileRef`/revision contracts | Existing session ingest already skips unchanged files; preserve that behavior. |
| Search | `AgentSessions/Search/SearchCoordinator.swift:248`; `AgentSessions/Indexing/DB.swift`, `searchSessionIDsFTS` | Existing search is lexical/FTS with fallback paths, not verified semantic retrieval. |
| Coverage gap | No `state.vscdb` reference under `AgentSessions`; upstream `docs/backlog.md`, Cursor Desktop entry | Some Cursor conversation families remain uncovered. Do not claim every conversation on the machine is imported. |
| Native toolchain | `.github/workflows/ci.yml` requires Xcode 26.3; local `xcodebuild` rejects the command-line-tools-only installation | Full application build and XCTest remain unverified locally. |

A separate upstream Segv diagnostic workflow [failed its control step](https://github.com/jazzyalex/agent-sessions/actions/runs/41528969501).
That is distinct from the passing main application CI run.

## Implemented locally

- `PersonalMemoryIndex.swift`: separate SQLite FTS5 memory index, recognized agent
  instructions/rules, explicit notes folders, section passages with exact line
  citations, quoted phrases and prefix-word search. Refreshes compare inode, size,
  nanosecond mtime and ctime. Source files are opened read-only; symlinks and large,
  binary or unsupported files are skipped/reported. Missing roots retain cached
  evidence with notices; authoritative scans remove deleted derived records.
- `PersonalSearchView.swift`: native results, source filters, source-membership map,
  modification-date timeline, original evidence inspector and cited context copying.
  The map displays at most 24 matches; it makes no inferred semantic claims.
- `PersonalSearchWindow.swift`: conversation search delegates to the existing
  `SearchCoordinator` and provider-backed `SearchSessionStore`. Dialogue previews
  retain speaker/event IDs, cap at 12 messages/24,000 characters, and explain
  title/tool-only matches. The existing pending-navigation bridge opens transcripts.
- `AgentSessionsApp.swift:457`: **Search → Personal Search…**, Shift-Command-K.
- Fork bundle identity, application-support/cache/archive locations, keychain
  service, probe ownership, runtime tooling guard and OpenCode plugin identity are
  separated from the upstream app. The upstream Sparkle feed/key are removed and
  startup is guarded when no fork feed is configured. Local signing is ad hoc;
  no signed/notarized fork release is claimed.

The source map is a navigation tool. Current results do not distinguish an adopted
decision from an assistant proposal automatically. Context packets explicitly
label their contents historical source evidence, not new instructions or current facts.
Memory refresh is on opening the window, explicit refresh or a source change; there
is no background filesystem watcher yet. Conversation coverage follows enabled upstream providers.

## Verification

| Check | Result |
| --- | --- |
| `bash scripts/personal_search_checks.sh` | 38 behavior checks passed against isolated fixtures. |
| `bash scripts/personal_search_render_check.sh <temporary-output>` | New SwiftUI view compiled/linked; 9 view-model checks passed; results/light, map/dark and timeline/light rendered with generated example data. Renders visually inspected; wrapped picker label fixed. |
| `bash scripts/personal_search_fork_checks.sh` | Bundle/update configuration checks passed; actual compiled `AppRuntime.swift` recognizes the fork as an application and an unrelated bundle as tooling. |
| `node --test integrations/opencode-presence/presence.test.mjs` | 2 tests passed after presence namespace changes. |
| Localization validator unit tests excluding the 3 Apple-compiler-dependent cases | 24 passed. The other 3 require Xcode's absent `xcstringstool`; they were not represented as passing. |
| `python3 scripts/validate_localization_catalogs.py --skip-xcstringstool` | 1,569 application keys and 6 Info.plist keys valid; existing Simplified Chinese coverage retained. |
| All application Swift files parsed with `swiftc -frontend -parse` | 459 files parsed; one existing return-formatting warning in unchanged `AgentCockpitHUDView.swift:1390`. Parsing is not full application type checking. |
| Source test-method inventory | 4,044 → 4,047; 3 added, none removed. This is a source inventory, not an executed XCTest count. |
| `plutil -lint` on both Info.plists and project.pbxproj | Passed. New Swift sources registered with the repository's `xcode_add_file.rb`. |
| `python3 scripts/check_docs_publish.py`; `git diff --check` | Passed. |
| Full Xcode application build | Blocked: `xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer directory '/Library/Developer/CommandLineTools' is a command line tools instance`. Full XCTest and live provider/window integration are still unverified. |

The render harness emitted macOS sandbox/XPC notification warnings but exited zero
and produced the expected images. It uses its own defaults suite, generated files,
temporary database and no private conversation content.

A separate metadata-only-output live check indexed 34 actual local memory/instruction
files from 4 available default source roots with 0 notices. An unchanged second refresh
skipped all 34. Across 50 warm keyword queries, median was 0.527 ms and p95 0.929 ms.
These are small-corpus memory-index measurements, not results for the large conversation
archive, end-to-end UI latency, semantic quality, or a comparison with Supermemory.
The temporary live index is outside the repository and is not a deliverable.

## Recommended next work

1. **Complete native qualification.** Install/select Xcode, build with signing disabled,
   run `scripts/xcode_test_stable.sh`, compare both test bundles, and exercise real
   conversation search, previews, enablement changes and closed-window navigation.
2. **Measure retrieval before adding an answer agent.** Assemble 30–50 real questions
   with source judgments; compare current search with local semantic and hybrid
   retrieval. Measure correct-source recall, top-result quality, latency and whether
   rejected/superseded ideas are misrepresented. Current keyword search is the baseline.
3. **Add consistent project scope and exclusions.** Apply the same scope to memories,
   sessions, previews, graph results and any future agent tools. Preserve exact root
   identity for same-named clones. This addresses upstream [issue #87](https://github.com/jazzyalex/agent-sessions/issues/87).
4. **Close source-coverage gaps.** Investigate Cursor `state.vscdb` artifact families
   and prove identity joins/deduplication before writing an importer. Show discovered,
   imported, skipped and unsupported sources instead of silently claiming completeness.
5. **Add an evidence-backed memory layer.** Extract candidate decisions, rejected
   approaches and open questions with speaker/source provenance and reviewable
   supersession. Keep source material distinct from model conclusions and user approval.
6. **Agent access and continuity.** Expose scoped search and cited context packets over
   a local CLI/MCP interface once retrieval is qualified. Preserve source authority and
   token limits. Do not bulk-copy every project's rules into every new agent session.
7. **Efficiency and maintenance.** Debounced filesystem watching, per-file transactions
   for large sources, measured retrieval limits, and query caching can follow real
   workload measurements. Centralize the fork identity after full native validation;
   upstream currently scatters it across several subsystems, creating merge overhead.

No claim of superiority over Supermemory is established by this implementation.
