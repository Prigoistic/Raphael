# One notch: Raphael search moves into Starling

Raphael no longer draws anything in the notch. Starling is the only notch app and
gains a search page backed by Raphael's index.

## Contract

- `raphael search <query> --json [--kind K] [--limit N]` prints one JSON array:
  `[{ "kind": "conversation" | "memory" | "instruction", "id", "title", "snippet",
  "agent"?, "project"?, "date"? (ISO 8601), "open" }]`.
  `open` is the URL that shows the hit in Raphael, so clients never build URLs.
- Raphael registers the `raphael` URL scheme:
  - `raphael://session/<session-id>` opens the main window on that conversation.
  - `raphael://source?path=<absolute path>&line=<n>` opens the window on that passage.
  - `raphael://search?q=<query>` opens the window with the query typed.

## Raphael

- Delete the notch strip, its placement logic, intro, the notch toolbar toggle,
  the notch quick-search panel and its hotkey, plus their settings and docs.
- Usage data models stay where something else still shows them.

## Starling

- Search page in the notch: open with a hotkey (⇧⌘Space) or the search button on hover.
- Types into a field, runs `raphael search --json` (debounced, cancelled on the next key),
  shows up to 6 hits; arrow keys move, Return opens `open`, Escape closes.
- If the `raphael` CLI is missing the page says how to install it.
