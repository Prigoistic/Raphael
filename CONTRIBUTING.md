# Contributing to Raphael

Start with the [documentation index](docs/README.md) and
[development guide](docs/development.md). Read the closest `AGENTS.md`, preserve
existing work, and keep each change focused.

## Choose the right boundary

- **Native app:** `apps/macos`, with personal search under
  `AgentSessions/PersonalSearch`. Reuse the existing provider parsers and search
  adapters. New Swift files need Xcode target membership.
- **Website:** `apps/web`, a dependency-free static site. Its archive uses fictional
  records and must remain separate from visitors' local files.
- **Product documentation:** top-level `docs`. Preserve dated evidence and inherited
  references rather than rewriting history as current validation.

The native targets still use the `AgentSessions` module name. A filename or
project rename must update target membership, fixtures, scripts, and tests together.

## Verify the change

| Change | Checks |
| :--- | :--- |
| Documentation and repository structure | `make check-repo`; check image paths and changed fragments, and inspect new visual assets. |
| Shared or native behavior | `make check`; add state/behavior coverage for bugs. |
| Personal-search presentation | `make preview`, inspect generated renders, and exercise the affected live interaction. |
| Website | `make web-check` and rendered desktop/mobile checks. Exercise changed controls, keyboard navigation, empty states, and copy/handoff behavior. |
| Full native qualification | `make build` and `make test` with Xcode; report unavailable tooling explicitly. |

Describe what changed, what you ran, and what remains unverified. A successful
syntax check does not establish an interaction works, and a generated render does
not establish live provider coverage. Do not present a configured workflow as a
hosted CI pass.

## Protect sources and attribution

Use generated or sanitized fixtures. Never commit live conversations, memory
indexes, credentials, or local source settings. Keep original passages distinct
from generated conclusions; a historical instruction is not a new user request.

Retain upstream licenses, notices, and [source provenance](docs/provenance.md).
Credit website assets separately. See [data handling](SECURITY.md) for sensitive
reports.
