# Validation

## Homebrew install checks

The [v0.1.0 release run](https://github.com/Prigoistic/Raphael/actions/runs/51084147304)
passed the app disk image smoke test. The [Homebrew bundle](https://github.com/Prigoistic/homebrew-tap/blob/2c8e3ec/Casks/old-raphael.rb)
has separate local checks. There is no hosted Homebrew install test.

### Revision 3

On Apple silicon, Homebrew 7 installed `0.1.0,3` in a disposable prefix and upgraded
an existing `0.1.0,2` install without a deprecated hook warning. Both agents used
Homebrew’s stable CLI path even with an older manual executable on PATH.
The upgrade restored a missing Claude Code command and preserved a customized
Codex skill. The server listed six read-only MCP tools. Opting out skipped setup,
and a normal reinstall restored the missing skill. These checks used disposable
profiles. Intel CLI execution remains unverified.

### Revision 1

Local checks reported on 2026-12-31 covered `old-raphael` revision 1 on Apple silicon.

- A fresh Homebrew install placed the app and linked `raphael`. An isolated upgrade from
  `0.1.0` to `0.1.0,1` passed signature checks for the app and CLI. The upgrade
  fixture used the original app repacked as a ZIP because mounting the old disk
  image stalled.
- In disposable Claude Code and Codex profiles, setup ran twice successfully.
  The MCP server listed six read-only tools. Uninstall removed the integrations.
- The [CLI test script](../apps/macos/tools/raphael-cli/scripts/test.sh) passed
  28 tests. Intel CLI execution and live provider conversations were outside
  this check.

## Current summary

The current native product has one search workspace, conversation type filtering,
an original-source inspector, local file indexing, and `raphael://` links. A local
SwiftPM development app has been built and exercised. The website is publicly
hosted and its preview uses fictional data.

For current runs see [GitHub Actions](https://github.com/Prigoistic/Raphael/actions).
The counts below belong to earlier revisions.

| Area | Historical qualification |
| :--- | :--- |
| Native focused checks | 40 memory cases, runtime identity, 2 Cursor executable-name cases, 12 local-source cases, presence, and catalog shape checks passed. |
| Native fixture UI | 39 view-state checks and nine generated renders passed. |
| Local API | 124 isolated behavior checks and a synthetic HTTPS browser flow passed; actual Instinct/archive handoff is separate. |
| Website | 29 tests, module/build checks, desktop and 320/390 px navigation checks passed; see [website evidence](website.md). |
| Full native qualification | Hosted CI, Xcode 26.3 on macOS 26: 3,983 tests, 3,976 passed, 7 skipped, 0 failed; catalogs compiled and matched the extracted texts. The development Mac has no Xcode. |
| Hosted CI | [Run 50944110848](https://github.com/Prigoistic/Raphael/actions/runs/50944110848) passed every step on `c58ea8b`. |
| Distribution | Universal `Raphael.dmg`, signed ad hoc, not notarized, no update feed; see [release build](#release-build--2026-12-22). |

The entries below preserve the evidence from individual passes. Earlier temporary
blockers, including the removed Geist license path, were resolved by later
repository-wide checks documented in [website evidence](website.md), and the
hosted startup failures by the runs in the table. Older
Search / Conversations split-state checks describe an earlier UI that was replaced
by the single-workspace change; they are not the current navigation contract.

## Release build — 2026-12-22

The price download was removed with the three tests that covered it. Native CI
[run 50957573221](https://github.com/Prigoistic/Raphael/actions/runs/50957573221) then
passed on `bf06335`: 3,980 tests, 3,973 passed, 7 skipped, 0 failed.

On the same commit,
[run 50957573413](https://github.com/Prigoistic/Raphael/actions/runs/50957573413) built
the release without publishing it: a 23 MB `Raphael.dmg` for Apple silicon and Intel.
`release_smoke.sh` checked its signature, version, license, architectures and linked
libraries, and that it holds no update feed, no build path and none of the upstream
author's services.

The app then ran for 30 seconds on each architecture, Intel through Rosetta, with one
sample Codex session and one memory file as its home folder. It indexed both and
opened no network connection. The system log is the evidence for that, and it first had
to show a control request.

In a second run, pictures of the main window showed two sample conversations and two
memory files, one conversation opened through a `raphael://` link, and a search that
found the other. That run opened no connection either. With the language set to
Simplified Chinese the menus were Chinese and most of the window was English.

Not covered: an Intel Mac, a real archive, settings and the graph page, OpenCode's
local status check, and the publish step, which runs only for a tag.

## Graphite identity — 2026-12-10

`make check` passed. `make preview` passed 69 view-model and render checks with nine
renders; the main-window render asserts the deepest sidebar, the window graphite list,
the accent leading edge on the selected result, accent match highlights, the gold wing,
the inspector's graph card, its accent ring and agent-coloured nodes, and that no
workshop vermilion or parchment pixels remain. `make preview-reader` passed 67 checks:
user turns are cards spanning the 600 pt column, assistant prose starts at the column's
leading edge, each assistant turn ends with its source line (the fixture's event IDs
carry no line, so only the path shows), and the window is #141415.
`make preview-settings` rendered nine panes dark only and checks each detail pane sits
on the window graphite. `make build-local` produced a dev app whose packaged icon was
inspected at 16, 32, 128 and 512 px. Not verified offscreen: toolbar items (the
Conversation | Graph control, share, copy and inspector toggle) do not draw in the
headless host. Source-line numbers are JSONL record indexes, which match file lines only
when the file has no blank lines.

## Conversation reader redesign — 2026-12-10

`make preview-reader` links `scripts/tests/TranscriptReaderRenderCheck.swift`
against the local build's testable module and renders the real
`TranscriptBlockListView` for a fictional session (user, assistant, tool call and
output, long Markdown reply with a code block, error) at 980 pt light, 980 pt
dark and 520 pt dark, with the appearance set on the window. 94 checks passed:
collapsed tool rows are one line, expanding one reveals its output, user bubbles
end at the column's trailing edge and shrink to short text, assistant prose
starts at the column's leading edge, text stays within 720 pt, every body fits
the row height the controller measured, and the paper matches the appearance.
The first runs failed the fit check at 520 pt (body 284 pt in a 268 pt row):
heights were measured from the table's width while the invalidation followed
the clip view's frame. Measuring from the clip view fixed it. Not covered:
inline images, find highlighting, cross-row selection and the live app window.

## Settings redesign — 2026-12-10

`make preview-settings` builds the module with `build_local_native.py --compile-only`,
links the real `PreferencesView` from its testable objects into a headless harness, and
renders General, Active agents, Unified Window, Advanced, Codex CLI, Kimi Code, OpenCode
and About in light and dark, plus each overflowing pane scrolled to its end (26 PNGs).
The harness fails if the sidebar repeats a pane, drops About or shows Droid, or if two
renders are byte-identical. The settings keys read by the Settings files are the same
139 before and after. Rendering limits: the sidebar's selected row draws black and
switches draw in their inactive-window colour, because offscreen capture has no
vibrancy and the harness cannot be the key window. Local API is included now that its
password verifier lives in a file instead of the Keychain. Not yet done: the live
app window, and XCTest (no full Xcode).

## Live session CPU — 2026-12-10

Baseline: the previous build in the background with Starling running used
11.3–19.9 % CPU (median about 15 %) in six 60 s runs. A 30 s `sample` put about
71 % of presence time in re-parsing Claude transcripts that were being written
(roughly half of that creating ISO date formatters) and about 21 % in the `ps`
command-line matcher. The new build, in the background with Starling running
and agents writing transcripts, used 0.98, 0.48 and 0.43 % in three 60 s runs
with the main thread free. Watching that build's feed for 4 minutes found the
same live agents as the step-1 build. One pid row at a time shows as a `log:`
row instead, because three Claude processes share the home folder and the
older folder-based transcript match picks a different one each probe. An
earlier build of this change dropped every process row between probes: the
cache was trimmed with the 10 s base TTL and a failed `ps` emptied it. Both
now keep the bridged rows.
`make check-agent-command-line` compares the new matcher with results recorded
from the old one for 548 `ps` shapes (498 real, sanitised; 50 edge cases) and
34 basename cases against `URL(fileURLWithPath:)`. Prefilter mutations failed
it with 35 and 1 mismatches. Outside the repository, two checks were run
against copies of the new logic: the early-stopping tail parse against the old
full parse on 47 real transcripts (6,966 time points, 0 mismatches; 5,021
without the fallback), and the backward line scan against
`split(separator: "\n")` on 3,033 texts (0 mismatches; 1,700 without the
CR rule). XCTest was not run (no full Xcode here).

## Graph view — 2026-12-10

Edge rules live in one file (`RaphaelGraph.swift`) compiled into the app and,
through a symlink, into `raphael-cli`. The CLI's Swift Testing suite ran 22 tests on fixtures,
9 of them for the graph: project and parent edges, housekeeping and guardian
exclusion, files in a project or in Claude's per-project memory folder (not
the home folder), Markdown and wiki links among indexed files, touched files
only on request, the one-hop local graph, the layout coming to rest, and `related`
output. A mutation that dropped the guardian rule failed 2 tests. A failing
test exposed a real bug: `standardizingPath` dropped `/private` from existing
paths, so links between files under `/private` were lost. The fix normalises
paths without touching the filesystem.
`make preview` renders the graph in light and dark. In the render check, the
fixture layout comes to rest and its positions stay the same 300 ms later.
On the real index (277 nodes, 279 edges), the layout came to rest in 231 ticks
and 1.30–1.31 s in 3 runs. A headless host of the real view used 7–22 % CPU for
2 s, then 0.0 % in every later 1 s `top` sample over 20 s, in 3 runs. The only
exception was a 2 % sample when the harness took its screenshot. Not yet done:
the live app window (another Raphael build was running), pointer interaction
(hover, drag, scroll zoom), and full Xcode/XCTest.

## Share with another agent — 2026-12-10

`raphael-cli` tests pin the share prompt text (the `s:` id and `session_context`,
no dialogue), find a `RepoHandover.md` entry through `search --kind instructions`
after indexing it with the real `PersonalMemoryIndex`, and check that a catch-up
pack names that handover; reverting the instruction rule or the prompt fails them.
Starling's suite pins the same prompt text. The prompt for a real Codex session,
given to headless Claude Code with only the Raphael MCP tools allowed, produced one
`session_context` call with that id and a summary naming the session's folder. The
personal-search render shows "Share with" in the conversation inspector. Opening
the agent in a terminal and the live feed's indexed session id were not exercised
in the running app.

## Agent access — 2026-12-10

`raphael-cli` passed 10 behavior tests on fixture databases (housekeeping and
guardian exclusion, agent/project filters, denied-path withholding, catch-up
budget and omission marking, MCP initialize/list/call, installer commands). A
mutation removing the guardian filter failed its test. Against the real index,
search took 0.07–0.32 s per process and a catch-up pack for a Codex session was
3,233 characters. A headless Claude Code session using only the MCP tools
identified that Codex session, its request and findings in three tool calls. The
dialogue backfill was in progress (239 of 456 sessions) when measured; sessions
not yet re-ingested return a pointer to their transcript. Full Xcode/XCTest
remain unverified here.

## Provider-wide sharing — 2026-12-06

An explicitly selected Cursor or Grok provider-wide grant now admits eligible
local transcripts under that provider's configured data root, including sessions
without a project identity. The original project-specific grants retain their
behavior. Isolated checks verify provider and path boundaries and the existing
Local API checks; `make check` passed with 129 Local API behavior checks. The
native app built with the local SwiftPM development pipeline. Full Xcode/XCTest
and a real Instinct search for the newly enabled grants remain unverified.

## Cursor and Grok sources — 2026-12-06

Cursor and Grok conversation providers are enabled by default on new setups;
existing preferences remain intact. Grok memory roots, global instruction files,
and Markdown session summaries were exercised with isolated fixtures, including
case-insensitive filename deduplication and an alternate `GROK_HOME`. On this Mac,
the installed app displayed as Grok Build identifies its data folder as `.cursor`.
The installed Raphael source panel showed Cursor / Cursor CLI with 58 readable
transcripts and Grok CLI with no saved history. These counts do not prove the
provenance or completeness of each transcript. Project Markdown outside recognized
memory and instruction paths still requires an explicit Notes source. Remote Local
API grants are independent and unchanged.

The native SwiftPM build, personal-search render checks, and final `make check`
passed; the latter includes 46 memory and 124 local API behavior checks. Full
Xcode/XCTest remain unverified here.

## Native password diagnosis — 2026-11-08

The reported web login rejection is not treated as a proven encoding or Keychain
bug. Inspection found one running Raphael instance, the expected listener, and a
saved credential. Eight isolated password cases (spaces, reserved symbols,
Unicode, combining marks and trailing spaces) round-tripped and verified correctly.
No user password or stored verifier was inspected by the agent.

The native Local API pane now offers **Check saved password**. Inside Raphael it
compares the entered password with the saved verifier, then checks whether the
running service holds that exact credential version. It reports only status;
no HTTP endpoint or request logging was added. Checks do not change credentials,
stop the server, grant scopes, or create a web session. Password saves are also
read back and compared before reporting success.

The production core passes 124 isolated behavior checks, including encoded-form
login for all eight password cases, serialized credential comparisons and service
invalidation. The original 68 checks remain. Ten English/Chinese catalog entries
were added while all 1,631 previous entries remained unchanged. The complete
`make check` run passed; the final help-text addition was followed by catalog
validation (1,641 app keys) and repository checks. A new local native build passed
and was installed. Full Xcode/XCTest qualification remains unavailable here.

The owner exercised the native check and it reported a mismatch with the saved
credential; the save button was disabled for the attempted replacement. They
subsequently confirmed saving a replacement privately. The running app now serves
port 4777, its existing HTTPS tunnel returns 200 for the login page, and an
unauthenticated search request redirects with 303. A fresh browser login page was
opened. The owner then confirmed successful sign-in, and browser inspection
confirmed the authenticated “Search shared sources” heading without reading result
contents. This confirms the owner's web login; Instinct vault setup and retrieval
are separate checks.

## Instinct browser connection — 2026-11-07

Implemented the PDF proposal's required HTML browser interface as an opt-in native
Network-framework server. All source grants start excluded and no server starts on
launch. JSON was optional and is not implemented. The new native Settings pane,
loopback server, authentication, scoped retrieval and original-passage pages are
part of the app; the public painted website remains a fictional demo.

Verification completed:

- `make check` passed, including 68 new Local API behavior checks, 40 memory cases,
  runtime identity, 2 Cursor cases, 12 local-source cases, presence, catalog shape,
  and all 29 website tests/build.
- `make preview` passed 39 view-state checks and wrote nine generated native views.
- The complete SwiftPM app built, passed deep/strict ad-hoc signature verification,
  and launched. The installed app was updated with a recoverable previous bundle.
  Live Settings inspection confirmed the new Local API pane, no saved password,
  sharing off, a disabled Start button, and every source scope unchecked.
- A checksum-verified official Cloudflare client exposed only a synthetic test
  server. The actual HTTPS browser flow passed password login, explicit scope
  selection, quoted-phrase search through `PersonalMemoryIndex`, a cited passage,
  secret-file exclusion, no-scope refusal, sign-out and refusal of an old passage
  after sign-out. Desktop and 390 px layouts were inspected; mobile had no
  horizontal overflow. No browser console errors appeared.
- Real browser testing reproduced and fixed two issues: `no-referrer` suppressed
  the POST Origin needed by CSRF checks, and GET form encoding preserved `+` where
  quoted phrases needed spaces. The final response uses origin-only referrers;
  form decoding preserves encoded literal plus signs and decodes form spaces.
- The catalog adds 28 English/Chinese Local API keys while preserving all 1,603
  previous entries unchanged. Its 1,631-key baseline passes shape checks. All 24
  portable localization-validator tests passed. The attempted full 27-test run
  had three compiler-dependent errors solely because `xcstringstool` is absent.

Limits: full Xcode build/XCTest, Apple catalog compilation/extraction, physical
notch hover, and every live conversation-provider API path are not qualified by
these checks. The renderer emitted existing AppKit/XPC warnings; the native build
retained inherited warnings and missing CLT search-path warnings, with no final
build errors. No real archive was sent through the test tunnel. The owner's
password, source selection, vault handoff and Instinct's own live search remain
separate acceptance steps. Deterministic exclusion rules cannot guarantee that
unlabelled secrets or private prose are recognized; reviewed scopes remain required.

See [setup and boundaries](instinct.md) for routes, expiry, limits and revocation.

## Repository presentation and documentation — 2026-11-05

The README now uses the approved returning arch, current generated native images,
and links to a first-run guide, documentation index, and identity reference. Source
coverage and architecture explain file discovery, Cursor CLI limitations, FTS5
retrieval, and source-membership maps. No native runtime or website behavior was
changed in this pass.

`make check` passed, including all 40 memory cases, runtime checks, 2 Cursor CLI
cases, 12 local-source cases, presence, catalog shape, and 29 website tests/build.
`make preview` passed 39 view-state checks and produced nine native renders; the
README's results, map, timeline, and quick-search images use those generated
fixtures. The isolated AppKit renderer emitted XPC-service warnings but completed
successfully, and the published fixture images were visually inspected.

GitHub's Markdown renderer produced all four README tables and seven images. The
rendered document and expanded galleries were inspected at desktop and 390 px;
all images loaded and no horizontal overflow was observed. The banner is valid
SVG with the same path geometry as the approved website symbol. Local document
and image links were checked. Full Xcode/XCTest and distribution qualification
were not rerun or claimed for this documentation change.

The latest inspected hosted run, on `01f2527`, still ended in
[startup failure](https://github.com/Prigoistic/Raphael/actions/runs/41804693310).
Local checks passing does not resolve that separate hosted-CI failure.

## Initial qualification boundary

The first implementation's local checks passed before the standalone import:
38 memory-index behavior checks, 9 view-model checks with native UI renders,
fork-runtime identity checks, 2 presence tests, 24 localization-validator unit
tests, catalog shape checks, and application syntax parsing. Three new native
XCTest methods were added; no existing test methods were removed.

The Raphael import changes directory layout and product identity. Its focused
checks are rerun from the new layout; the root CI workflow records ongoing results.
The native workflow builds the full application and runs both XCTest targets.
Do not treat a syntax check or a source test-method inventory as executed XCTest.

The development Mac has Swift command-line tools but no full Xcode installation.
`xcodebuild` reports that the active developer directory is
`/Library/Developer/CommandLineTools`. A full native development executable has
since compiled and launched through SwiftPM with the installed macOS 26.5 SDK.
Apple catalog compiler checks, the Xcode build pipeline, and XCTest remain separate
and unverified in this environment.

## Single search workspace — 2026-11-04

The duplicate Search / Conversations selector, destination model, separate query
snapshots, and Browse conversations menu action were removed. Conversations is
only a type filter. The full reader is selected by record kind, so it works in
Everything and Conversations without a second Full conversation action.

The full native SwiftPM app built, passed deep/strict signature verification,
and was installed and relaunched. Live checks confirmed the header has no
workspace selector, a real conversation renders directly from Everything,
Everything → Conversations → Everything keeps the same query, editing the query
under Conversations updates that same shared search, and the same main window
identifier and splitters (240 / 612) remain. Command-F opened transcript Find
under Everything. Rendered fixture views and the live workspace were inspected.

`make preview` passed 39 checks and wrote nine generated renders. Former
per-destination navigation assertions were rewritten for the requested unified
query/filter contract; indexing, source evidence, keyboard selection, handoff,
and notch sizing coverage remain. Three checks and one render were added in
net, including reader rendering under both type filters. The full reader in the
fixture harness uses generated placeholder content; the live check exercises
the real provider reader. Full Xcode/XCTest remain unavailable. `make check`
remains blocked by the shared checker requiring the concurrently removed website
Geist license asset; no website files were changed for this native UI correction.

## Notch quick search — 2026-11-04

The full native SwiftPM app built, passed deep/strict signature verification,
and was installed and relaunched. Live checks verified the workspace entry point,
Command-Shift-Space, search-field focus, a real local conversation query, Up/Down
and Return handoff to the full conversation reader, and a memory result opening
its original passage in Search with the query retained. A query with no matches
showed explanatory guidance; Escape removed the panel content, and the app
shortcut reopened it. The launcher, full results, and empty state were visually
inspected. Physical hover and outside-click dismissal were not automated.

The actual notch host initially reproduced a clipping failure: its old
preference-based measurement retained a 440 × 220 fallback while the larger
search content painted outside it. Geometry-change observation fixes that frame.
The focused render harness now compiles the production notch model/root/hosting
view (with a stub for legacy quota wing content) and checks initial measurement
and growth when records arrive. These checks fail against the old implementation
with the expected fallback-size assertion and pass against the fix.

`make preview` passed 36 view-state checks and wrote eight generated renders
(12 checks and three renders added; none removed). The local native checks also
passed: 40 memory cases, runtime/icon metadata, two Cursor CLI discovery cases,
12 local-source cases, two presence cases, and localization catalog shape. Build
warnings remain in inherited code and CLT search paths; there are no final build
errors. Full Xcode/XCTest and Apple catalog compilation remain unavailable.
`make check` is still blocked at the shared repository checker by the concurrent
website removal of the required Geist license path; that work was preserved.

## Native identity checks — 2026-11-04

The full SwiftPM app compiled, packaged, passed deep/strict code-signature
verification, and was installed and relaunched. The running executable and
bundle executable field are Raphael. AppIcon.icns is explicitly declared and
bundled; all ten PNG icon dimensions match their asset-catalog declarations.
The in-app mark uses an explicit file image for the local build and a named
asset fallback for Xcode. The live workspace wordmark/mark/accent and generated
icon were visually inspected. Only the Raphael app was found running in the
relevant app inventory. Upstream attribution remains in About and the license.

Native checks passed: 40 memory cases, runtime/icon metadata, 2 Cursor CLI-name
cases, 12 local-source cases, 2 presence cases, catalog shape validation, and 24
view-state checks with five generated renders. The 24 portable localization
validator tests passed. Its three additional compiler tests cannot run because
xcstringstool is absent without full Xcode; all 27 test methods are retained.
The reviewed catalog baseline now contains 1,603 keys: 34 Raphael-name keys were
added, and every one of the previous 1,569 keys and its translations was verified
unchanged. Permission descriptions were updated in English and Simplified Chinese.

The overall `make check` is currently blocked before native checks by concurrent
website work removing `apps/web/public/assets/geist-LICENSE.txt`, a path still
required by the repository checker. That website change was preserved. The native
targets were run directly and passed; no repository-wide pass is claimed for this
snapshot. Full Xcode/XCTest qualification remains separate.

## Shared Search / Conversations UI — 2026-11-04

The native app compiled, packaged, passed signature verification, and was
installed and relaunched. Both destinations now use one persistent split-view
hierarchy and the same search field, sidebar, result cards, inspector, footer,
and appearance. The full provider transcript reader is embedded in the inspector
with a compact Messages / Find / More toolbar. Its existing provider reload
capability hydrates a lightweight selection before the full reader paints it;
focused local-file monitoring follows the selected conversation.

The actual view-model/render harness passed 24 checks (9 added; none removed) and
wrote five generated renders, including both conversation appearances. Checks
cover per-destination queries, filters, selection, presentation, full-conversation
handoff, and selection arriving after asynchronous retrieval. The required
repository checks passed, including the existing native focused checks, runtime
identity, presence, catalogs, and web checks. The final embedded-reader change
was then verified by another full native build, the 24 view-state checks, and
live interaction.

Live Search → Conversations and Search → Full conversation → Search checks kept
one window identifier and the same two splitter values (240 / 612). A full local
transcript rendered real message and tool blocks; its toolbar fit the inspector
without clipped role controls or an automatic second search field. Returning to
Search preserved the original query. Temporary QA input was cleared afterward.
Generated light/dark renders and the live full reader were visually inspected;
private transcript screenshots were not written to the repository. XCTest and
physical notch hover remain outside this qualification.

## Local-source mode checks — 2026-11-04

The native app was rebuilt, signature-verified, installed with framework symlinks
preserved, and relaunched. Live checks confirmed that Conversations no longer
shows Codex authentication or Claude retrying banners, the upstream promotion is
absent, and old usage settings open the Active agents pane. The local activity
preferences were visually inspected. A runtime snapshot found one Raphael
process, no child executables, and no open TCP sockets; this is a point-in-time
observation, not a claim about every possible explicit action.

All required `make check` checks passed: 40 memory-index cases, 2 CLI-name cases,
12 new local-source cases, runtime identity, presence, catalogs, and website checks.
The first static-server test attempt was blocked by the sandbox's loopback policy;
the same checks passed with local loopback access. `make preview` passed 15
view-model checks and wrote three generated native renders.

The 12 local-source cases execute the production defaults configuration and
provider activation method bodies, with spies replacing service construction.
They verify retirement of legacy tracking preferences, preservation of local
sources and presence, stable preference routing, and no account-service starts.
They do not replace full model integration tests or XCTest. The local compiler
reported inherited warnings, including missing CLT developer library search paths;
there were no final build errors. Physical notch hover remains unautomated.

## Native workspace checks — 2026-11-04

The revised workspace passed 40 memory-index checks, 15 view-model checks with
three generated native renders, 2 Cursor CLI executable-name checks, runtime
identity checks, presence tests, catalog validation, and repository checks.
The full native executable compiled through the locked SwiftPM development build;
the packaged application passed ad-hoc code-signature verification and launched.
Live checks confirmed a single main window, Search → Full conversation → Search
navigation, preserved queries, the Sources sheet, and the enabled Notch control.
The final installed layout was visually inspected. Physical notch hover was not
automated; the existing hover implementation is retained.

A live conversation handoff exposed a debug assertion when the fast index could
not open. The assertion is replaced by a visible notice and the existing direct
file-search fallback. Failed database initialization now closes its connection,
the busy timeout is applied before WAL setup, and cache migration runs before
index connections open. The crash report established the failing initialization
path, but did not expose the underlying SQLite error. Two additional XCTest
methods cover Cursor executable aliases and injected database-open failure;
these methods were syntax-checked but have not run in XCTest on this Mac.

## Standalone import checks — 2026-11-03

The renamed/nested Raphael application passed 38 memory checks, both runtime
identity cases, 2 presence tests, 24 localization-validator unit tests, catalog
shape validation, and parsing of all 459 application Swift files. The native
personal-search view compiled and rendered; all 9 view-model checks passed.
The generated Raphael previews were visually inspected. Project/plist and
repository structure/link checks passed, with all source/fixture files staged.

The private repository was created and the source pushed to `main`. GitHub
registered both workflows as active with Actions enabled, but the initial push
and explicit dispatches reported `startup_failure` before any jobs were created.
The API/CLI did not expose a specific cause; no hosted build or test pass is claimed.
Action version tags were verified to exist. Inspect the
[repository check run](https://github.com/Prigoistic/Raphael/actions/runs/41679426697)
and [native check run](https://github.com/Prigoistic/Raphael/actions/runs/41679434508)
for GitHub's current details before treating CI as qualified.

## Reproduce

```bash
make check
make preview
make build-local  # Swift command-line tools and compatible macOS SDK
make build  # Xcode required
make test   # Xcode required
```

Previews are generated with example data, isolated defaults, and a temporary index.
They do not contain private conversations or live memory contents. The inherited
implementation review is retained under
`apps/macos/docs/reviews/2026-11-03-personal-search.md` as historical evidence.

## Coverage and performance

The prior prototype indexed 34 local memory/instruction files from four available
default roots and skipped all 34 on an unchanged refresh. That verifies a small
local memory corpus only. It does not establish complete conversation coverage,
semantic retrieval quality, or superiority over another memory product.

Current source-map edges encode membership, not semantic causation. Decision
extraction, semantic retrieval, and additional Cursor Desktop storage support are open work.
