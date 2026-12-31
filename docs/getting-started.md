# Getting started

[Install v1 with Homebrew](../README.md#install) for the feature-frozen 0.1.0 Mac
app, CLI and optional agent integrations. The original `Raphael.dmg` contains
only the app. V1 and v2 share an app path and data folder. Install only one.

## Build it from source

You need macOS 14 or later, Python 3, Swift command-line tools, and a compatible
Apple SDK. The [install notes](../README.md#install) say what the released app does
not have, such as notarization.

```bash
git clone https://github.com/Prigoistic/Raphael.git
cd Raphael
make build-local
```

The script prints a fresh `Raphael.app` path inside `.local/apps`. Open that exact
bundle in Finder, or use `open` with its printed path. Builds are ad-hoc signed for
local development; the script neither replaces an existing output nor launches
the app. Build dependencies are resolved from the checked lock file.

For SDK selection and the full Xcode route, see [development](development.md).
Node.js 22+ is required for website and shared checks, not for the native build.

## Add your context

1. Open Raphael's main workspace. **Shift-Command-K** brings it forward while the
   app is active.
2. Open the **+** menu at the bottom of the sidebar (**!** if there are warnings)
   and choose **Sources…** to review conversation providers and file roots.
   A source label identifies the tool that wrote the saved record; it does not
   sign into that tool.
3. Choose **Add project** for a repository's memories and instruction files,
   including `AGENTS.md`, `CLAUDE.md`, and `.cursor/rules`.
4. Choose **Add notes** for a folder of ordinary Markdown, MDC, or text files.
5. Choose **Re-index memory files** from that menu after editing files. Read source notices if a folder is
   missing, unreadable, or beyond scan limits.

Default memory roots are listed in [source coverage](native-ux.md). Raphael does
not scan every file on the machine. Files in added roots are read without being
rewritten; the index is derived local storage.

## Find and reuse a source

Search for words you remember. File search supports quoted phrases such as
`"retry policy"` and prefixes for ordinary typed words. Conversation matching uses
the provider search pipeline, so its matching behavior can differ.

Choose **Results** to clear project and source filters, or narrow the search
with **Conversations**, **Memory** or **Instructions**. Select a conversation to
read it in the inspector. Use **Command-F** to find text in a readable transcript.

Open **Graph** to explore connections between records. A graph
edge is a recorded fact: a session ran in a project folder, was started by another
session, or a file sits in that folder or links to another indexed file. Nothing is
inferred from content. **Local** shows the results and their direct neighbours;
**Global** shows the whole index. Scroll or drag to pan, pinch or Command-scroll to
zoom, hover a node to trace its neighbours, and click it to open it in the inspector.

For file passages, **Copy with source** includes the original location and marks the
text as historical evidence. **Reveal file** opens its location. Check the source
before treating an older instruction or assistant suggestion as current truth.

## Open Raphael from other apps

Command-Shift-K brings the search window back while Raphael is active. Other apps
open it with `raphael://` links: Starling's notch search runs
`raphael search <query> --json` and opens each hit's `open` link in Raphael.
See [links into Raphael](native-ux.md#links-into-raphael).

## When something is missing

### Setup

Start with the [v1 install, upgrade and handoff instructions](../README.md#install).
Homebrew sets up detected agents during install and upgrade unless you opt out.
If an integration is missing, check these commands in Terminal.

```bash
brew list --cask --versions old-raphael
type -a raphael
command -v claude
command -v codex
```

- **App opens but the CLI is missing.** Cask `0.1.0` was app-only. Follow the
  [v1 upgrade steps](../README.md#upgrade-an-existing-v1-cask). A standalone disk
  image install is separate from Homebrew.
- **An older CLI runs first.** If `type -a raphael` lists a manual copy first,
  run `"$(brew --prefix)/bin/raphael" setup` to select the bundled CLI directly.
  On a standard Apple silicon installation this is `/opt/homebrew/bin/raphael setup`.
  Use that same executable for the setup flags below.
- **An agent is missing.** If its `command -v` check prints nothing, make its CLI
  available on PATH in this shell. Run `raphael setup --dry-run` to preview detection.
  A dry run leaves registrations and files unchanged.

#### If setup hangs

If a manual setup command hangs, press **Control-C**. Setup checks MCP registration before writing the command
or skill and can wait indefinitely for an agent. Run the relevant commands
one at a time to isolate the blocked step.

| Agent | Check registration | Retry setup for this agent only |
| --- | --- | --- |
| Claude Code | `claude mcp get raphael` | `raphael setup --claude` |
| Codex | `codex mcp get raphael` | `raphael setup --codex` |

A missing registration is expected before first setup. If the Claude check itself
hangs, interrupt it and try `(cd ~ && claude mcp get raphael)` to check whether
the working directory matters. You can still configure Codex separately.

If already registered, check locally that the executable exists and its argument
is `mcp`. Setup preserves existing registrations and custom files, so using the
Homebrew executable alone will not repair a stale registration. After setup,
restart the agent and try the [handoff examples](../README.md#continue-a-conversation-in-another-agent).

### Indexing

Open the Mac app and wait for **Indexing…** to finish. The app builds the index.
Setup connects agents to it. Choose **Results**, clear the query and check
**All sources**. With the CLI installed, `raphael recent --limit 1` checks for
indexed conversations. Keep the output private.

| Symptom | Next step |
| :--- | :--- |
| Missing conversations | In **Sources…**, check the provider count. For a disabled provider, open **Settings → Agents**. For **No saved history found**, check that the agent saved a supported local history. Enable **Include agent sub-sessions** if needed. |
| Cursor shows **Title only** | Older stores can expose metadata alone. Raphael cannot search the missing message text. |
| Missing or stale files | Use **Add project…** for rules and memories or **Add notes…** for ordinary Markdown and text. Choose **Re-index memory files**. Check source warnings for unreadable folders or scan limits and try a narrower folder. |

### Get help safely

Use the [install and support form](https://github.com/Prigoistic/Raphael/issues/new/choose)
with a fictional example. Issues are public. Keep private conversations, paths,
credentials and unredacted logs out of reports. Follow the [security policy](../SECURITY.md)
for sensitive issues.

[Source coverage](native-ux.md) · [Development](development.md) ·
[Validation limits](validation.md) · [Privacy](../SECURITY.md)
