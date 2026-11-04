<p align="center">
  <img src="docs/images/raphael-banner.svg" alt="Raphael — a personal search workspace connecting conversations, memories, instructions, and notes" width="100%">
</p>

**[Visit Raphael](https://raphael-henna.vercel.app)** · [Try the product preview](https://raphael-henna.vercel.app/#preview)


<p align="center">
  <strong>Find the conversation. Recover the context.</strong>
</p>

<p align="center">
  <code>macOS 14+</code> &nbsp; <code>Local memory indexing</code> &nbsp; <code>Early development</code>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#sources">Sources</a> ·
  <a href="#website">Website</a> ·
  <a href="docs/architecture.md">Architecture</a> ·
  <a href="docs/roadmap.md">Roadmap</a>
</p>

Raphael brings conversations, agent memories, project instructions, and notes into
one native search workspace. Find a past discussion, inspect the original source,
and copy cited context for whatever you work on next.

![Raphael's source map connecting search results to their original sources](docs/images/source-map.png)

<sub>Screenshots show the native interface rendered with generated example data. Map connections indicate source membership.</sub>

## What you can do

| Feature | What it does |
| :--- | :--- |
| **Search across tools** | Browse supported agent histories alongside memory files and selected notes. Use keywords, quoted phrases, and source/type filters. |
| **Read the evidence** | Inspect original passages with file and line citations. Conversation previews retain speaker and event identifiers. |
| **Explore the archive** | Switch between a results list, a map of sources, and a timeline of recorded activity and file modifications. |
| **Carry context forward** | Copy an excerpt with its source attached, ready to use in another conversation. |
| **Keep indexing light** | Refresh changed memory files incrementally while keeping original files read-only. |

## A closer look

<table>
  <tr>
    <td width="50%">
      <strong>Results</strong><br>
      Search matches beside the original passage.
    </td>
    <td width="50%">
      <strong>Timeline</strong><br>
      Browse results by recorded modification or activity date.
    </td>
  </tr>
  <tr>
    <td>
      <a href="docs/images/results.png"><img src="docs/images/results.png" alt="Raphael results list and original-source inspector" width="100%"></a>
    </td>
    <td>
      <a href="docs/images/timeline.png"><img src="docs/images/timeline.png" alt="Raphael timeline view with dated source passages" width="100%"></a>
    </td>
  </tr>
</table>

## Sources

| Source | Examples |
| :--- | :--- |
| **Conversations** | Supported local histories from Claude Code, Codex, Cursor, and other supported agents. |
| **Memories** | Codex memories, Claude project memory folders, and project `MEMORY.md` files. |
| **Instructions** | `CLAUDE.md`, `AGENTS.md`, `.cursor/rules`, `.claude/rules`, and legacy `.cursorrules`. |
| **Notes** | Markdown and text files in folders you explicitly add. |

Use **Add project** for a project's memory and instruction files, or **Add notes**
for a notes folder. Source availability depends on what each tool stores locally;
some Cursor Desktop storage formats remain unsupported. See the
[coverage and validation notes](docs/validation.md).

The added memory index and its search run on your Mac. Original files stay
read-only. Search and local agent activity require no provider sign-in. Inherited account/usage
monitoring and cloud polling are retired; see [data handling](SECURITY.md).

## Quick start

Raphael currently builds from source. You'll need **macOS 14 or later** and
a compatible Apple SDK with Swift command-line tools for `make build-local`, or
**Xcode** for the standard build and XCTest. Focused checks also use Node.js;
native CI targets Xcode 26.3.

```bash
git clone https://github.com/Prigoistic/Raphael.git
cd Raphael

make check
make build-local
```

The local build prints the path to a new `Raphael.app` under `.local/apps`.
See the [build guide](docs/development.md) for SDK compatibility. The repository
is currently private, so cloning requires an authorized GitHub account.

For the standard Xcode build, open the project:

```bash
open apps/macos/AgentSessions.xcodeproj
```

Run the **AgentSessions** scheme, then choose **Search → Search Raphael…** or
press **Shift-Command-K**. The Xcode project and scheme retain their inherited
names; the visible product is Raphael.

| Command | Purpose |
| :--- | :--- |
| `make check` | Run repository, memory-index, runtime, presence, catalog, and website checks. |
| `make preview` | Render the search interface using generated fixtures. |
| `make build` | Build the native Debug app without signing. Requires Xcode. |
| `make test` | Run both native XCTest targets. Requires Xcode. |
| `make web-check` | Check, test, and build the website. Requires Node.js 22+. |
| `make web-preview` | Build and serve the local website preview. |

## Website

A single-page introduction that paints itself: public domain masterpieces are
repainted live, stroke by stroke, the name is written with a pen, and headings write
themselves. Chapter navigation, artwork notes and a source catalogue frame a working example
archive. Search, filters, source map,
timeline, and cited context copying run in the browser with fictional records. The
preview never opens visitors' files.

![Raphael website: the name written in ink on a painted Roman tablet above a repainted School of Athens](docs/images/website-desktop.jpg)

```bash
make web-check
make web-preview
```

Open `http://127.0.0.1:4763`. Requires Node.js 22 or later. The site is in
[`apps/web`](apps/web); [website setup](docs/website.md) covers builds, deployment,
and validation. The public website is hosted at
[raphael-henna.vercel.app](https://raphael-henna.vercel.app/).
The landing page includes the source build commands; repository access is required.
Raphael has no published npm package or public installer yet.

## Current status

The first implementation includes keyword search, memory indexing, source
previews, context copying, the source map, and the modification timeline.
Focused local checks and native view renders have passed.

**Full application and live provider integration are not yet qualified.** See
[validation](docs/validation.md) for verification evidence and CI status.

Next priorities are semantic retrieval evaluated against real questions, exact
project exclusions, reviewed decision history, and local CLI/MCP access. These
are [planned work](docs/roadmap.md).

## Project layout

```text
Raphael/
├── apps/
│   ├── macos/       Native app, provider adapters, tests, and fixtures
│   └── web/         Static landing page and interactive example archive
├── docs/            Architecture, setup, roadmap, validation, and screenshots
├── scripts/         Repository-level checks
├── .github/         CI workflows
├── Makefile         Development commands
├── LICENSE          Retained MIT license
└── NOTICE           Source attribution
```

The personal-search implementation lives in
[`apps/macos/AgentSessions/PersonalSearch/`](apps/macos/AgentSessions/PersonalSearch).

[Development guide](docs/development.md) · [Architecture](docs/architecture.md) ·
[Roadmap](docs/roadmap.md) · [Contributing](CONTRIBUTING.md)

## Built on Agent Sessions

Raphael builds on [Agent Sessions](https://github.com/jazzyalex/agent-sessions),
originally by **Alexander Malakhov**, and is independently maintained.

The original MIT license and third-party notices are retained.
See [LICENSE](LICENSE), [NOTICE](NOTICE), and [source provenance](docs/provenance.md).
