# Raphael

A personal search workspace for conversations, agent memories, project instructions, and notes.

Raphael brings local Claude, Cursor, Codex, and other supported agent histories
together with memory files such as `CLAUDE.md`, `AGENTS.md`, and Cursor rules.
Inspect the original evidence, explore its sources, and carry cited context into your next conversation.

**Status: early native macOS implementation.** Keyword search, memory indexing,
source previews, a source-membership map, and a modification-date timeline are
implemented. Semantic retrieval, reviewed decision history, and CLI/MCP access
are planned. Full application build and live provider integration require further
qualification; see [validation](docs/validation.md).

![Raphael source map with generated example data](docs/images/source-map.png)

The preview uses generated example data. Connections indicate source membership.

## Features

- Search conversations through the inherited provider/search pipeline and memory files through local SQLite FTS5.
- Add project instruction/memory folders or explicitly selected Markdown/text notes.
- Inspect original passages with file/line citations and conversation excerpts with speaker/event identifiers.
- Switch between results, source map, and timeline; copy cited context packets.
- Incrementally index changed memory files while keeping original source files read-only.

## Get started

macOS 14 or later is required for the app. Swift command-line tools are sufficient
for the focused memory and runtime checks; building the full app requires Xcode.
Native CI uses Xcode 26.3, matching the inherited toolchain baseline.

```bash
git clone https://github.com/Prigoistic/Raphael.git
cd Raphael
make check
make build      # Requires Xcode
```

Open `apps/macos/AgentSessions.xcodeproj` in Xcode and run the `AgentSessions`
scheme. In the app choose **Search → Search Raphael…** or **Shift-Command-K**.
Use **Add project** and **Add notes** to select additional sources.

The Xcode project, module, and scheme retain their inherited names so existing
provider code, fixtures, and test targets keep their relative paths.
Raphael uses its own app identity and storage; upstream automatic updates are disabled.

## Repository layout

```text
apps/macos/             Native app, Xcode project, provider adapters, tests, and build support
  AgentSessions/PersonalSearch/   Memory index, search UI, and conversation bridge
docs/                   Raphael architecture, development, roadmap, provenance, and validation
scripts/                Repository-level checks
.github/workflows/      Repository checks and native macOS build/test workflows
```

Start with [development](docs/development.md), [architecture](docs/architecture.md),
and the [roadmap](docs/roadmap.md). Existing provider reference material lives
under `apps/macos/docs/`; Raphael's current product documentation lives in `docs/`.

## Attribution

Built on [Agent Sessions](https://github.com/jazzyalex/agent-sessions), originally
by Alexander Malakhov. See [NOTICE](NOTICE), [provenance](docs/provenance.md), and
the retained [MIT license](LICENSE). Raphael is independently maintained.
