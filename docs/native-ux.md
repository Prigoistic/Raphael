# Native workspace and source coverage

Raphael has one search workspace. **Everything**, **Conversations**, **Memories &
notes**, and **Instructions** in the sidebar filter the same result list. There is
no second Search / Conversations switch, independent conversation search state,
or separate conversation browser. Query text, source filtering, and display mode
stay in place when the type filter changes. Command-Shift-K opens this workspace.

Selecting a conversation directly mounts the full provider transcript reader in
the same inspector used for memory files. It works under Everything as well as
Conversations, without a second Full conversation step. The reader has Messages,
Find, and More controls; Command-F searches the selected readable conversation.
Copy/export/view-format actions remain available there. Provider reload
capabilities hydrate selected local transcripts, and focused file monitoring
keeps an open conversation current. Activity links and notch results use this
same list and inspector.

The initial source inspector shows short starting steps. A source is opened after
the user chooses a result or searches. **Sources** lists conversation providers,
context-file roots, notices, and next steps. **Add project** includes memory and
instruction files; **Add notes** includes ordinary Markdown and text notes.
Internal agent sub-sessions are excluded from Search by default; the Sources
sheet can include them explicitly. Original records remain in the conversation
browser, and source files remain read-only.

## Notch

The main workspace has **Quick search** and **Notch** controls. Quick search opens
a compact search panel below the camera notch (top centre on a display without one).
The collapsed launcher reads **Raphael / Search** instead of an unlabelled hairline.
Hover previews the panel without taking keyboard focus; click the launcher or the
search field to type. Search → Quick search and Command-Shift-Space also open it
while Raphael is active. This is an app shortcut, not a system-wide hotkey.

The panel shows recent local records before typing and up to eight matches after
typing. Source labels distinguish memories/instructions from conversations and
identify title-only Cursor records. Up/Down selects, Return opens the original
record in the existing main workspace, and Escape or an outside click dismisses.
Empty and searching states have explicit guidance. **Open Raphael** continues the
query in the full workspace; **Add sources** opens source management when no
records match. Turning Notch off hides the launcher. The optional desktop activity
panel still shows running local agents independently of this search panel.

The panel reuses SQLite FTS5 memory retrieval and the provider conversation search
coordinator, with a 180 ms typing debounce, cancellation, and deep scanning off.
It performs no provider sign-in or remote agent query. The panel has separate
query state, so merely previewing it does not replace the main workspace query.

## Local files, without provider accounts

Raphael's search reads saved files on this Mac; a Claude or Codex source label
identifies where a record came from. Search does not send a request to that agent.
Live activity uses local process/presence detection independently of account status.
Detection is best-effort; remote sessions without local records are outside its scope.

The inherited usage monitor caused the reported authentication warnings. Its model
activation methods now refuse account-monitoring activation, including from retained
legacy callers. Startup retires usage/cloud/probe preferences, without changing
credentials, local source paths, or agent-source enablement. Automatic cloud poll
entry points and probe cleanup launches were removed. The active notch, footer,
menu, settings, and conversation-list flow no longer expose quota/auth controls.
Legacy code and identifiers remain for upstream compatibility, with no new
product feature flag. Explicitly resuming an agent remains a separate user action.

## Cursor / Cursor CLI

| Source | Current coverage |
| :--- | :--- |
| Project transcript JSONL | Searchable conversation text. |
| Supported ACP persistence | Searchable through the existing ACP parser. |
| Ordinary chat databases without a transcript | Title/location metadata only. Results say **Title only**; copied message evidence is disabled. |
| Project `AGENTS.md`, `CLAUDE.md`, `.cursor/rules`, legacy `.cursorrules` | Indexed as instructions after adding the project. Indexing a file does not assert Cursor currently activates that rule. |
| Cursor User Rules and cloud memories | Not automatically imported; no dedicated local CLI memory store is claimed. |

Cursor documents that its CLI loads project instructions and rules in
[Using Agent in CLI](https://cursor.com/docs/cli/using) and
[Rules](https://cursor.com/docs/rules). Its local chat paths and database schemas
are implementation observations, not a documented storage contract. CLI
[configuration overrides](https://cursor.com/docs/cli/reference/configuration)
do not by themselves prove that every chat store follows those paths. Raphael's
custom data-root setting remains available in Cursor settings.

The executable resolver accepts `agent`, `cursor-agent`, and the `cursor` shim,
preferring a candidate whose help advertises resume or continue support.

## Validation boundary

The isolated checks cover original-source indexing, Cursor project rules, default
single-workspace state, initial selection, source counts, filters, chronology,
and cited context. Cursor executable-name checks use temporary mock executables.
The current render harness passes 39 view-state checks and writes nine generated
views, including the same conversation reader under Everything and Conversations.
The focused native checks include 40 memory-index cases and 2 CLI-name cases.
The full local app built, passed code-signature verification, and was exercised
for same-window conversation handoff, query preservation, Sources, and notch
visibility. Physical hover was not automated.
Native views are rendered with generated fixtures; live private data is not saved
in the repository. Full Xcode/XCTest qualification remains separate. See
[validation](validation.md) and [development](development.md).
