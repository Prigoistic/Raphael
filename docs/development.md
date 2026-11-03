# Development

## Layout

`apps/macos` is the native application boundary. It contains the Xcode project,
app sources, both XCTest targets, fixtures, third-party sources, and native scripts.
Relative paths inside that directory preserve the inherited application layout.
Top-level `docs` describes Raphael; `apps/macos/docs` retains provider/build reference material.

The static landing page and fictional browser preview live in `apps/web`.
Use `make web-preview` for local development and `make web-check` for focused
website validation. See [website setup](website.md).

## Commands

From the repository root:

```bash
make check       # Repository, native focused checks, catalogs, and website checks
make preview     # Compile/render the actual new UI using generated fixtures
make build       # Full native Debug build, unsigned; Xcode required
make test        # Both native XCTest targets; Xcode required
```

Open `apps/macos/AgentSessions.xcodeproj` and select the `AgentSessions` scheme.
Build output retains the executable/project name `AgentSessions`; the visible
product name is Raphael and its bundle identity is `io.github.Prigoistic.Raphael`.
Its main application-support folder is `~/Library/Application Support/Raphael`.
No automatic migration of an earlier prototype's local data is claimed.

## Editing and qualification

The personal-search implementation is in `apps/macos/AgentSessions/PersonalSearch`.
Conversation adapters and parsers are inherited from Agent Sessions. Prefer those
existing boundaries over duplicating transcript import logic.

Use `apps/macos/scripts/xcode_add_file.rb` for new Swift files. Run it from
`apps/macos`, following its `PROJECT TARGET FILE GROUP` arguments. The project
requires the Ruby `xcodeproj` gem for that editing script, not for normal builds.

The native CI workflow selects Xcode 26.3 and runs focused checks, full app build,
localization extraction, and both XCTest targets. The local command-line-tools-only
environment cannot replace that qualification. See [validation](validation.md).

Upstream release/deployment tooling is retained as reference inside the native
module. Raphael has no configured release signing, notarization, or update feed;
use the root Makefile and Raphael workflows for development.
