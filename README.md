<p align="center">
  <img src="docs/images/raphael-banner.svg" alt="Raphael — find your way back to an idea" width="100%">
</p>

<p align="center">
  A personal search workspace for conversations, memories, instructions, and notes.<br>
  Built for your Mac. Grounded in your original files.
</p>

<p align="center">
  <a href="https://raphael.latentantics.xyz/">Visit Raphael</a> ·
  <a href="https://raphael.latentantics.xyz/#preview">Explore the product preview</a> ·
  <a href="#install">Install</a> ·
  <a href="docs/getting-started.md">Get started</a>
</p>

<p align="center">
  <code>macOS 14+</code> &nbsp; <code>Local keyword search</code> &nbsp; <code>v1 · 0.1.0</code>
</p>

> **Raphael v1's app is feature-frozen.** 0.1.0 is its only app release.
> Homebrew packaging can change independently. Cask version `0.1.0,3` bundles
> that same app with the CLI and agent setup. Work continues in a separate app, Raphael v2.

Raphael helps you find a conversation you remember, recover the project rules
behind it, and carry the original context into your next session. One workspace
brings supported local agent histories together with memory files and folders you
choose. Search and local activity tracking require no Claude or Codex sign-in.

![Raphael's current native workspace, with type filters, search results, and an original-source inspector](docs/images/results.png)

<sub>Native images use generated fixtures. The public browser preview uses fictional records. Neither includes private conversations.</sub>

## One workspace, from question to source

- **Search together.** Results, Conversations, Memory, and Instructions
  filter the same query and result list. Select a readable conversation to open its
  transcript directly in the inspector.
- **Keep the source attached.** Inspect original passages and copy context with file,
  line, or session references. Reveal the local file when you need to check it.
- **See the archive differently.** Results, Graph, and Timeline are views of the same
  records. Graph edges are recorded relationships only (folder, parent session,
  file links); dates reflect recorded activity or file modification.
- **Open from anywhere.** `raphael search --json` returns hits with a `raphael://`
  link that opens each one in the main workspace. Starling uses it for search in
  the notch.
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
| **Selected notes** | Markdown, MDC, and text files under folders added with **Add notes**. Notes appear under **Memory**. |

Cursor CLI transcripts and supported ACP stores are readable. Some older Cursor
chat databases provide only a title and location; those results say **Title only**
and do not offer copied message evidence. Cursor User Rules and cloud memories
are not automatically imported.

Use **Sources → Add project** for project memory and rules, or **Add notes** for
ordinary notes. See [source coverage](docs/native-ux.md) for default roots
and unsupported formats.

## Install

These commands install **Raphael v1** on macOS 14 or later (Apple silicon or Intel).
**Already using v2? Skip this install and upgrade.** Both apps share a name and data folder.

### Fresh install

The [Homebrew cask](https://github.com/Prigoistic/homebrew-tap#raphael-v1) installs the app and CLI.
Revision `0.1.0,3` automatically connects detected Claude Code and Codex CLIs on install
and upgrade. Agents get read-only access to indexed conversations and notes across
projects. Retrieved text may reach their providers.

```bash
brew install --cask prigoistic/tap/old-raphael
```

To skip automatic setup, put `HOMEBREW_RAPHAEL_SKIP_SETUP=1` immediately before
`brew install` or `brew upgrade`. Existing connections remain in place.

### Upgrade an existing v1 cask

Quit Raphael first. This upgrades only the Raphael cask.

```bash
brew update && brew upgrade --cask prigoistic/tap/old-raphael
```

### Connect Claude Code or Codex

Open Raphael to index your saved conversations. The original `Raphael.dmg` contains
only the app. Homebrew includes the read-only MCP server and handoff instructions.

If you install an agent later or need to retry, run `"$(brew --prefix)/bin/raphael" setup`.
This selects the bundled CLI even if an older copy comes first on your PATH.
For one agent, skip automatic setup and add `--claude` or `--codex` to the setup command.

### Continue a conversation in another agent

Restart the configured agent after setup. The original chat must be saved locally
and indexed by Raphael. Type the example **in the receiving agent's prompt**.

| Receiving agent | Example |
| --- | --- |
| Claude Code | `/raphael continue my last Codex conversation` |
| Codex | `$raphael continue my last Claude conversation` |

Before removing the cask, run `"$(brew --prefix)/bin/raphael" uninstall` to remove agent registrations and generated files.

### Setup and indexing troubleshooting

- **Missing a command?** Check the [installed cask and CLI path](docs/getting-started.md#setup).
  Run `raphael setup --dry-run` to see which agents Raphael detects.
  [Setup](apps/macos/tools/raphael-cli/README.md) preserves existing MCP registrations and custom instructions.
- **Setup hangs?** [Check each agent separately](docs/getting-started.md#if-setup-hangs).
- **Missing results?** Open the Mac app and let indexing finish. Check **Sources…**
  for saved histories and file warnings, then try words from the source.
  See [indexing checks](docs/getting-started.md#indexing).

For [install or support issues](https://github.com/Prigoistic/Raphael/issues/new/choose),
use fictional examples. Keep private conversations, paths, credentials and raw logs out of public reports.

### Checks and install verification

[Repository checks](https://github.com/Prigoistic/Raphael/actions/workflows/ci.yml) · [Native macOS](https://github.com/Prigoistic/Raphael/actions/workflows/macos.yml) · [Release and disk image checks](https://github.com/Prigoistic/Raphael/actions/workflows/release.yml)

Homebrew installation and agent setup are tested separately from GitHub Actions.
[Local checks](docs/validation.md#homebrew-install-checks) on Apple silicon covered
a fresh install, upgrade from revision 2, opt-out and reinstall. The revision 3
installer ran without the Homebrew 7 deprecation warning. Intel CLI execution remains untested.

### Release notes

- **Not notarized.** The app is signed ad hoc, without an Apple developer account.
  The cask clears the quarantine flag so it opens. If you download `Raphael.dmg`
  from [Releases](https://github.com/Prigoistic/Raphael/releases) yourself, macOS
  blocks the first launch until you allow it in System Settings → Privacy & Security.
- **Not beside Raphael v2.** Both are `/Applications/Raphael.app`, and both use
  `~/Library/Application Support/Raphael`. Uninstall this cask before you install v2,
  or uninstalling it later removes v2's app. The folder is never removed.
- **No in-app updater.** Homebrew handles cask upgrades. The app makes no network request to
  addresses outside your Mac by itself. Prices for cost estimates are built in, so
  they age.
- **It adds a plugin to OpenCode.** If OpenCode is on this Mac, the app puts a small
  local plugin in `~/.config/opencode/plugins/raphael-presence` to see which sessions
  are running. Turn OpenCode off in Settings a minute before you uninstall, and the
  app takes the plugin out again.
- **Simplified Chinese is incomplete.** Most menus and settings are translated.
  150 texts are still in English, among them most of the main window and the graph.
- **Direct download.** The original `Raphael.dmg` contains only the app. The Homebrew bundle includes the CLI.

## Build from source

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
4. Press **Shift-Command-K** to bring the search window back from anywhere in Raphael.

[First-run guide](docs/getting-started.md) · [SDK and build details](docs/development.md)

## How memory and relationships work

Memory and instruction files are split into bounded passages with original line
ranges and indexed with **SQLite FTS5**. File search uses keyword and quoted-phrase
matching with BM25 ranking. Conversations use the existing provider search
pipeline. These are separate retrieval paths presented in one workspace.

The current system does not use embeddings, a metacognitive engine, generated
answers, or inferred semantic relationships. The map connects a record to its
source.

[Architecture](docs/architecture.md) · [Privacy and data handling](SECURITY.md)

## Connect to Instinct

**Settings → Local API** adds an optional password-protected browser search page.
The native server binds only to `127.0.0.1`; an HTTPS tunnel makes it reachable when
you choose. Sharing is off at launch, every source starts excluded, and each query
must select from the scopes you explicitly shared. The app keeps only
a password verifier, in a file that your account alone can read; changing access settings or stopping the server revokes sessions.

[Connection guide](docs/instinct.md) covers setup, tunnel origins, browser routes,
fixed exclusions, and the separate live test with Instinct. Known secret patterns
and marked internals are blocked, but unlabelled sensitive text still needs review.
The painted website and its fictional preview remain separate from this connection.

## The website

[The current website](https://raphael.latentantics.xyz/#v1) has the v1 install steps and an interactive v2 preview using fictional sessions. The [website source](apps/web/README.md) includes the preview and its tests. The waitlist is a demo. It discards email addresses and sends no mail.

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

Live provider coverage is partial. See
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
