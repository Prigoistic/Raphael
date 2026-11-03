# Validation

## Current qualification boundary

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
`/Library/Developer/CommandLineTools`. Full local application build, Apple catalog
compiler checks, and live provider/window integration are unverified in that environment.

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
