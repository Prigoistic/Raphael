<p align="center">
  <img src="docs/images/raphael-banner.svg" alt="Raphael — find your way back to an idea" width="100%">
</p>

<p align="center">
  A personal search workspace for conversations, memories, instructions, and notes.<br>
  Built for your Mac. Grounded in your original files.
</p>

<p align="center">
  <a href="https://raphael-henna.vercel.app/">Visit Raphael</a> ·
  <a href="https://raphael-henna.vercel.app/#preview">Explore the product preview</a> ·
  <a href="docs/getting-started.md">Build and get started</a>
</p>

<p align="center">
  <code>macOS 14+</code> &nbsp; <code>Local keyword search</code> &nbsp; <code>Early development</code>
</p>

Raphael helps you find a conversation you remember, recover the project rules
behind it, and carry the original context into your next session. One workspace
brings supported local agent histories together with memory files and folders you
choose. Search and local activity tracking require no Claude or Codex sign-in.

![Raphael's current native workspace, with type filters, search results, and an original-source inspector](docs/images/results.png)

<sub>Native images use generated fixtures. The public browser preview uses fictional records. Neither includes private conversations.</sub>

## One workspace, from question to source

- **Search together.** Everything, Conversations, Memories & notes, and Instructions
  filter the same query and result list. Select a readable conversation to open its
  transcript directly in the inspector.
- **Keep the source attached.** Inspect original passages and copy context with file,
  line, or session references. Reveal the local file when you need to check it.
- **See the archive differently.** Results, Graph, and Timeline are views of the same
  records. Graph edges are recorded relationships only (folder, parent session,
  file links); dates reflect recorded activity or file modification.
- **Return quickly.** Quick search opens a compact panel at the notch or top centre
  of your display, with recent records, keyboard selection, and a handoff to the
  main workspace.
- **Keep source files intact.** The memory index is derived storage. Refreshing it
  updates changed passages without rewriting your files.

<details>
<summary>See the source map and timeline</summary>

| Source map | Timeline |
| :--- | :--- |
| ![Source membership map with an original-source inspector](docs/images/source-map.png) | ![Recorded activity and file-modification timeline](docs/images/timeline.png) |

</details>

## Sources

| Source | Current coverage |
| :--- | :--- |
| **Agent conversations** | Supported saved histories through the inherited provider adapters, including Claude Code, Codex, and Cursor / Cursor CLI. Availability depends on local files and enabled sources. |
| **Memory files** | Codex memories, Claude project memory folders, `MEMORY.md`, and files inside supported memory folders. |
| **Project instructions** | `AGENTS.md`, `CLAUDE.md`, `CLAUDE.local.md`, `CURSOR.md`, `.cursor/rules`, `.claude/rules`, and legacy `.cursorrules`. |
| **Selected notes** | Markdown, MDC, and text files under folders added with **Add notes**. Notes appear under **Memories & notes**. |

Cursor CLI transcripts and supported ACP stores are readable. Some older Cursor
chat databases provide only a title and location; those results say **Title only**
and do not offer copied message evidence. Cursor User Rules and cloud memories
are not automatically imported.

Use **Sources → Add project** for project memory and rules, or **Add notes** for
ordinary notes. See [source coverage](docs/native-ux.md) for default roots,
unsupported formats, and the notch controls.

## Quick start

The native app currently builds from source. The repository is private, so you
need an authorized GitHub account to clone it. There is no published npm package
or signed public installer.

Requirements: **macOS 14 or later**, **Python 3**, and **Swift command-line tools
with a compatible Apple SDK**. Full Xcode is an alternative build route and is
required for XCTest. Node.js 22+ is used for website and shared checks.

```bash
git clone https://github.com/Prigoistic/Raphael.git
cd Raphael
make build-local
```

Open the `Raphael.app` path printed by the build under `.local/apps`. The script
creates a fresh development bundle; it does not replace or launch a running app.

1. Open **Sources**, review local conversation sources, and choose **Add project**.
2. Search for words from a discussion or file. Refine the same search with a type
   filter or source picker.
3. Select a result to read its evidence. Use **Copy with source** for file passages or
   the conversation reader's copy controls to carry it forward.
4. Try **Quick search** or **Shift-Command-Space** while Raphael is active.

[First-run guide](docs/getting-started.md) · [SDK and build details](docs/development.md)

## How memory and relationships work

Memory and instruction files are split into bounded passages with original line
ranges and indexed with **SQLite FTS5**. File search uses keyword and quoted-phrase
matching with BM25 ranking. Conversations use the existing provider search
pipeline. These are separate retrieval paths presented in one workspace.

The current system does not use embeddings, a metacognitive engine, generated
answers, or inferred semantic relationships. The map connects a record to its
source. Semantic retrieval, reviewed decision history, and local CLI/MCP access
are [planned work](docs/roadmap.md), with evaluation before adoption.

[Architecture](docs/architecture.md) · [Privacy and data handling](SECURITY.md)

## Connect to Instinct

**Settings → Local API** adds an optional password-protected browser search page.
The native server binds only to `127.0.0.1`; an HTTPS tunnel makes it reachable when
you choose. Sharing is off at launch, every source starts excluded, and each query
must select from the scopes you explicitly shared. Passwords stay in Keychain;
changing access settings or stopping the server revokes sessions.

[Connection guide](docs/instinct.md) covers setup, tunnel origins, browser routes,
fixed exclusions, and the separate live test with Instinct. Known secret patterns
and marked internals are blocked, but unlabelled sensitive text still needs review.
The painted website and its fictional preview remain separate from this connection.

## The website

[raphael-henna.vercel.app](https://raphael-henna.vercel.app/) is a painted
introduction and interactive product preview. Five scenes are repainted in the
browser, with a pen-written name, self-writing headings, and a still-artwork
option. The new returning-arch symbol pairs an architectural doorway with a thread
that leads back to an idea; the open masthead leads into a paper chapter index.

![Raphael's painted landing page with its returning-arch symbol and Explore / Menu navigation](docs/images/website-desktop.jpg)

<details>
<summary>See the chapter index and mobile layout</summary>

| Paper chapter index | Mobile opening |
| :--- | :--- |
| ![Raphael's paper navigation index](docs/images/website-navigation.jpg) | ![Raphael website on a narrow phone viewport](docs/images/website-mobile.jpg) |

</details>

The preview mirrors the native workspace with fictional data. It does not connect
to your Mac, read your folders, or host your memory archive. The returning arch is
the website and repository identity; the installed native app retains its Roman R
mark until a separate app identity update.

```bash
make web-check
make web-preview
# Open http://127.0.0.1:4763
```

The site has no runtime package dependencies. Production is hosted on Vercel;
Git pushes do not deploy it automatically. See [website development and
deployment](docs/website.md), [identity](docs/design/identity.md), and
[artwork credits](apps/web/public/assets/CREDITS.md).

## Development and status

| Command | Purpose |
| :--- | :--- |
| `make check` | Repository boundaries, focused memory/runtime/Cursor/local-source checks, presence, catalogs, and website tests/build. |
| `make preview` | Run native view-state checks and render generated fixtures. |
| `make check-local-api` | Check authentication, HTTP parsing, export rules, scope isolation, and passage access with synthetic data. |
| `make build-local` | Build an ad-hoc signed development app with SwiftPM and a compatible Apple SDK. |
| `make build` | Build the unsigned native Debug app. Requires Xcode. |
| `make test` | Run both native XCTest targets. Requires Xcode. |
| `make web-check` | Check, test, and build the website. Requires Node.js 22+. |
| `make web-preview` | Build and serve the local website. |

**Early development.** The local app has been built and exercised, and focused
checks and generated renders have passed. Full Xcode/XCTest, complete provider
coverage, and signed distribution remain unqualified. The Actions workflows exist,
but the recorded hosted startup failure is not a CI pass. See
[validation](docs/validation.md) for evidence and limitations.

```text
Raphael/
├── apps/macos/      Native app, provider adapters, tests, fixtures, local build
├── apps/web/        Painted website and fictional product preview
├── docs/            Getting started, architecture, design, evidence, images
├── scripts/         Repository structure and private-data boundary checks
├── .github/         Repository and native CI workflows
└── Makefile         Development commands
```

[Documentation index](docs/README.md) · [Contributing](CONTRIBUTING.md) ·
[Changelog](CHANGELOG.md) · [Roadmap](docs/roadmap.md)

## Built on Agent Sessions

Raphael builds on [Agent Sessions](https://github.com/jazzyalex/agent-sessions),
originally by **Alexander Malakhov**, and is independently maintained. The native
Xcode project and module keep the inherited `AgentSessions` name for compatibility.
The original MIT license and third-party notices are retained.

[License](LICENSE) · [Attribution](NOTICE) · [Source provenance](docs/provenance.md)
