# Getting started

Raphael is an early native macOS application built from source. The public
[website preview](https://raphael-henna.vercel.app/#preview) is an example archive;
it never opens local files and is useful for exploring the layout before building.

## Build the native app

You need macOS 14 or later, Python 3, Swift command-line tools, and a compatible
Apple SDK. Repository access is required: the GitHub repository is currently
private. There is no npm installer, signed download, or notarized release.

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
2. Open **Sources** and review available conversation providers and file roots.
   A source label identifies the tool that wrote the saved record; it does not
   sign into that tool.
3. Choose **Add project** for a repository's memories and instruction files,
   including `AGENTS.md`, `CLAUDE.md`, and `.cursor/rules`.
4. Choose **Add notes** for a folder of ordinary Markdown, MDC, or text files.
5. Refresh after changing context files. Read source notices if a folder is
   missing, unreadable, or beyond scan limits.

Default memory roots are listed in [source coverage](native-ux.md). Raphael does
not scan every file on the machine. Files in added roots are read without being
rewritten; the index is derived local storage.

## Find and reuse a source

Search for words you remember. File search supports quoted phrases such as
`"retry policy"` and prefixes for ordinary typed words. Conversation matching uses
the provider search pipeline, so its matching behavior can differ.

Use **Everything**, **Conversations**, **Memories & notes**, or **Instructions** to
filter the same workspace. Changing the type filter keeps the query, source
picker, and display mode. Select a conversation to read it directly in the
inspector; use **Command-F** to find text in that readable transcript.

**Results**, **Graph**, and **Timeline** show the same filtered records. A graph
edge is a recorded fact: a session ran in a project folder, was started by another
session, or a file sits in that folder or links to another indexed file. Nothing is
inferred from content. **Local** shows the results and their direct neighbours;
**Global** shows the whole index. Scroll or drag to pan, pinch or Command-scroll to
zoom, hover a node to trace its neighbours, and click it to open it in the inspector.
Timeline dates are recorded activity or file-modification dates, not decision dates.

For file passages, **Copy with source** includes the original location and marks the
text as historical evidence. **Reveal file** opens its location. Check the source
before treating an older instruction or assistant suggestion as current truth.

## Quick search and the notch

Use **Quick search** or **Shift-Command-Space** while Raphael is active. The compact
panel opens at the camera notch, or top centre on other displays. Start from recent
records or type to search, select with Up/Down, and press Return to open a result
in the main workspace. Escape dismisses the panel.

Turn **Notch** on to show its launcher. Hover previews the panel; click to type.
This shortcut is scoped to Raphael rather than registered as a system-wide hotkey.

## When something is missing

| What you see | What to check |
| :--- | :--- |
| No project rules or notes | Add the folder using the appropriate Sources action, refresh, and check notices. |
| No conversations from a tool | Check source enablement and whether that tool saved a supported local history. Remote-only history is outside the current search boundary. |
| A Cursor result says **Title only** | Raphael found metadata but cannot read messages in that format. Reveal the file or explicitly resume it in Cursor CLI; message copying is disabled. |
| Extra internal agent chats | Sources can include agent sub-sessions; these are excluded by default. |
| No notch launcher | Turn Notch on in the workspace; Quick search also opens without hovering. |
| SDK or SwiftUI macro build errors | Use the SDK guidance in the development guide. A generic CLT install is not sufficient for every SDK/toolchain combination. |

Search does not require provider authentication. Explicitly resuming an installed
agent is a separate action and may require that agent's own setup.

[Source coverage](native-ux.md) · [Development](development.md) ·
[Validation limits](validation.md) · [Privacy](../SECURITY.md)
