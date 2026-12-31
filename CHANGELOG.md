# Changelog

## Homebrew packaging revision 3

The cask now uses Homebrew’s installer script to configure Claude Code and Codex without the deprecated postflight hook. The 0.1.0 app and CLI binaries are unchanged.

## Homebrew packaging revision 2

Install and upgrade now run agent setup automatically. Set `HOMEBREW_RAPHAEL_SKIP_SETUP=1` to skip it.

## Homebrew packaging revision 1

The `old-raphael` cask now ships the existing 0.1.0 app with a universal CLI, MCP server, Claude Code command and Codex skill. Run `raphael setup` to configure installed agents. The original disk image is unchanged.

## Website · Raphael v2 preview

The waitlist now shows a preview-only message with a short confetti burst. Email addresses are discarded locally. Reduced motion skips the animation.

The Raphael v1 section now copies a single Homebrew command for each of Install and Upgrade, explains automatic agent setup and links to the opt-out instructions.

Added a link from the v2 launch message to the original Raphael Mac app, with Homebrew instructions, GitHub links and a warning about sharing the v2 data directory.

Deferred the arch illustrations, compressed the valley and fonts, and added content hashes for browser caching.

Added an interactive tour of locate, brief, recall and open, linked to the selected project and its diff. The handoff now plays again after it leaves and returns to the viewport. Removed the replay control and mobile caption. Named the seven terminal agents and clarified which conversations are searchable.

Replaced fictional token savings with a local replay of 16 searches. The website, desktop and tablet compare v2 replies with full records counted on every search and once per session. The selected reply budget updates all three views.

Added a replayable handoff from a Claude Code conversation through Raphael memory to a Codex diff. The phone inbox, review thread and iPad now follow the desktop project and test result. Narrow layouts show one device at a time. Added a local memory privacy section.

Updated product navigation and replaced the demo toolbar with a short description and static agent logos. The phones now show a session inbox and a conversation. The tablet is a further 10% smaller.

The desktop, phone and tablet previews are 20% smaller, leaving more of the valley and terrace visible.

The Valley introduces Raphael v2 with an interactive desktop Memory graph. Select a node to inspect its sources, follow a session into the terminal, or edit a note in the preview. The Index controls simulate a scan of fictional projects. Switch agents, compare a change with its source, search local sample conversations, or rejoin a background session. A fresco arch and scroll-driven poppies frame the memory walkthrough. The feature grid and FAQ have been removed. Both phone mockups maintain iPhone 18 Pro Max proportions as the layout scales. The phone and tablet concepts adapt the v2 Graphite sidebar, terminal dock, Changes and Memory views. Select an agent or filter by space, open a cited decision from the project graph, and run a simulated test. All three screens share the session state and agent marks. The email form is a local preview. The original Mac release is unchanged.


## 0.1.0

The first and only release of this app.

- Prices for cost estimates come only from the table inside the app, dated 15 December 2026. It no longer downloads a newer table from the Agent Sessions website, and ignores one that an earlier build saved.

- Release workflow: a tag that matches the app version builds a universal `Raphael.dmg`, checks it, and publishes it with its sha256.

- The live-sessions feed carries each agent's terminal (`tty`, such as `/dev/ttys012`) when it is known, so Starling can tell when another source reports the same agent. `schemaVersion` stays 1.

- Raphael no longer draws anything in the notch: Starling is the one notch app and searches Raphael from there. Removed the notch strip and its placement setting (Notch, Desktop, Automatic), the notch intro, the Notch toolbar switch, the notch quick-search panel with its ⌘⇧Space shortcut and Search → Quick search, and the strip's click menu. Active agents is the desktop panel only; View → Active agents shows or hides it. Hiding the Dock icon now needs the pinned Active agents panel, and the Dock menu offers it only then. `raphael search --json` prints hits as a JSON array whose `open` URL shows each one in Raphael, and Raphael registers the `raphael://` scheme: `session/<id>`, `source?path=&line=` and `search?q=`.

- Restyle the app in graphite: one neutral dark ramp, the system font throughout (SF Mono for source lines, counts and paths) and a single green accent for selection, focus and matched words. Raphael is now dark only; the Theme setting and the View menu's Dark/Light items are gone. New app icon: a flat gold wing on a graphite tile; the sidebar and About show the mark beside "Raphael" in the system font. The bundled Alegreya and the pen-drawn wordmark are removed. The search window has four columns: a sidebar with search (⌘K), Results, Conversations, Memory, Instructions, Graph, your projects and the agents running now; the result list; the conversation with Resume in Terminal and Share with…; and an inspector, toggled from the toolbar, with the selected item's connections graph, linked items and details. Every result and every reply ends with a quiet source line naming the agent, the session folder and, when the session file records it, the line. The conversation and Graph views switch from a toolbar control.

- Live sessions: each Claude Code process is matched to the session Claude Code records for it (`~/.claude/sessions/<pid>.json`) before falling back to the newest transcript in its folder, so several sessions started in the same folder no longer swap rows. Claude Code's background daemon and its pre-warmed spare processes are no longer listed as waiting sessions.
- Local API: the access password verifier is stored in a private file (`~/Library/Application Support/Raphael/local-api-credential.json`, mode 600) instead of the Keychain, so launching Raphael never asks for your login password. A password saved by an earlier build must be saved again.
- Redesign the conversation reader in the native macOS style: your messages are cards across the reading column, assistant replies are unboxed text in SF Pro with the agent's name and colour at the start of each turn, errors sit in a soft red block, and tool calls are single quiet rows (symbol, tool, summary, duration) that expand with a spring to show their output beside a hairline. Text is capped at a 600 pt reading width. Role filter chips use SF Symbols. Find, selection and copy, images, raw/pretty JSON, archive restore and Session info are unchanged. A collapsed call followed by its output now reads as that call (for example "Bash sed -n …") instead of "2 tool calls". Row heights now follow the scroll view's width, so text is no longer clipped after a resize.

- Redesign Settings in the style of macOS System Settings: a sidebar of panes with quiet icon tiles, and each pane as a grouped form with plain labels, controls on the trailing side and short footnotes. Agent panes share one layout for the command-line tool and sessions folder. About shows the app icon, the name and the version, with plain links. Reset to Defaults moves to Advanced → Repair; the Close button is gone (use the window's close button or Command-W). Every setting and its stored key is unchanged.

- Live session detection now scans when agent transcripts change or a known agent process exits, plus a 30 s safety sweep, instead of polling every few seconds. The 2 s cadence remains only while Raphael is frontmost with a live view open. The Starling fast-poll hook is removed; `live-sessions.json` and `app.raphael.liveSessionsChanged` are unchanged. Unchanged transcript heads are no longer re-parsed, the tail is scanned backward by byte only to the newest usable line, and `ps` command lines are filtered before tokenising.

- Redesign the search window as a native three-column Mac layout: a sidebar with Everything, Conversations, Memories & notes, Instructions and Graph (with counts) plus one row per source, a toolbar search field, result rows with the matching words highlighted and an agent colour dot, and a reading pane with Share with…, Copy with source and Reveal in Finder in the toolbar. Graph mode shows the graph in the wide pane beside the results. The window header strip moves into the native toolbar and the name is set in Apple's New York serif. New app icon: the returning arch in ivory on a vermilion tile; the accent moves to the same vermilion, and agents share one colour set across rows, sidebar and graph.

- Replace the Map view with **Graph**: sessions, projects, memory and instruction files joined only by recorded facts (a session's folder, its parent session, files inside a project folder or Claude's per-project memory folder, and Markdown or `[[wiki]]` links between indexed files; files a session touched on request). Local shows the current results and one step out; Global shows the whole index. Pan, zoom, drag nodes, hover to trace neighbours, click to open a record in the inspector. The layout settles on a background task and then stops. `raphael related <id>` and the `related` MCP tool list the same neighbours.

- Add "Share with" to a conversation in search: it copies a short prompt naming the session (`s:` id) that asks the chosen agent (Claude Code or Codex, when installed) to call Raphael's `session_context`, then opens that agent in the session's folder with the resume terminal preference. No transcript text is pasted. The live-sessions feed now carries each running session's indexed id and folder so Starling can offer the same action.

- Index `RepoHandover.md` files written by `/handover` as instructions, for every folder agents worked in, and point catch-up packs at the project's newest handover entry.

- Add `raphael`, a read-only command-line and MCP (stdio) interface so local agents such as Claude Code and Codex can search past sessions, memory and instruction files and pull a bounded catch-up pack for one session. Search returns one line per hit; detail is fetched on demand within a character budget. Codex guardian reviews and housekeeping sessions are excluded, and text matching the export policy is withheld. `tools/raphael-cli/scripts/install.sh` registers it through each agent's own `mcp add` command.

- Record a filtered user/assistant dialogue per session at search ingest (`session_dialogue`), reusing the export policy's dialogue and secret checks. The search format version moves to 6 so existing sessions are re-ingested once.

- Add opt-in Cursor and Grok provider-wide conversation scopes for browser sharing, bounded to their local data roots, including conversations without a project identity. Existing project scopes and export filters remain in force.

- Discover Grok Build conversations by default and add its local memory and global instruction files to personal search when present, including Markdown session summaries. Cursor CLI keeps its existing conversation and project-rule adapters. Remote sharing remains explicitly scoped.

- Add a local saved-password check that distinguishes Keychain mismatch from an out-of-date server credential, verifies password saves by readback, and covers password form encoding and credential lifecycle with synthetic cases. The check never sends or displays the password or changes the running server.

- Add the opt-in Instinct browser connection: loopback-only native HTTP server, Keychain-backed password verification, signed expiring sessions, scoped HTML search and cited passages, fixed export exclusions, explicit Local API settings, and synthetic security/behavior checks. No source or tunnel is shared automatically.

- Refresh the repository presentation with the returning-arch banner, current native fixture images, a first-run guide and documentation index; clarify Cursor CLI coverage, local keyword retrieval, source-map meaning, and development versus release qualification.

- Replace the website monogram with a symbolic returning arch, and rebuild navigation as an open masthead with a compact Explore / Menu control and a paper chapter index.

- Refine the painted website with chapter navigation, artwork captions, guided preview examples, a source catalogue, honest feature notes, a complete colophon, and an optional still-artwork control.

- Add source build commands and clipboard copying to the landing page, state the private repository and Apple SDK requirements, and link the deployed website from the README.

- Align the website preview with the native app: shared three-pane workspace, the same four type filters, source picker, direct conversation reader, title-only Cursor handling, and functional quick-search, notch, Sources, and appearance controls.

- Use “your Agent” in the website’s opening story instead of naming one provider.

- Publish the painted Raphael website and interactive example archive on a separate Vercel URL. Refine local/privacy and Cursor CLI copy, repair fresh section links and painting fallbacks, and verify desktop/mobile layouts, citations, metadata, and branded 404 responses.

- Remove the duplicate Search / Conversations section switch. Conversations now only filters the shared search, preserving its query and source/display settings; selecting any readable conversation opens its full transcript in the existing inspector.

- Replace the empty/passive notch panel with Spotlight-style local quick search: visible launcher, recent records, live matches, arrow-key selection, Return to open, and Escape/outside-click dismissal.

- Give Raphael its own Roman monogram icon, wordmark, and pigment accent; update active loading/settings/permission text and route support to Raphael while retaining upstream attribution.

- Give Search and Conversations one persistent three-pane layout, shared controls and appearance, with full transcripts in the existing detail pane and independent browsing state.
- Remove inherited provider auth, usage polling, and quota prompts from Raphael; the notch now shows local agent activity and legacy usage preferences are retired.
- Make Search the default Raphael workspace, with full conversation browsing in the same window and a discoverable Notch switch.
- Clarify Cursor CLI transcript, title-only chat, and project-instruction coverage; add legacy `cursor-agent` executable discovery.
- Add a short starting guide, quieter source/status controls, sub-session filtering, and a reproducible SwiftPM native development build.
- Keep search available through direct-file fallback if the fast index cannot open, and initialize the cache before database connections.

- Rebuild the website as a painting being painted: five public domain scenes repainted live stroke by stroke, a pen-written logotype, self-writing headings, scroll held while writing with scroll-to-fast-forward, and finished scenes for reduced motion.
- Add an art-led Raphael website with the user-supplied School of Athens, warm paper, burgundy typography, and responsive layouts.
- Add a working fictional search preview with type filters, source map, timeline, original passages, and cited context copying.
- Add website checks, static build and preview commands, CI coverage, asset credits, and design/deployment documentation.

- Refresh the README with a Raphael banner, native UI gallery, source coverage, and development commands.

- Bootstrap Raphael as a standalone repository with native app sources under `apps/macos`.
- Add local memory/instruction search alongside the existing conversation search pipeline.
- Add original-source inspection, cited context copying, source map, and modification timeline.
- Separate Raphael identity, derived storage, probe ownership, and presence integration from upstream.
- Add focused checks, native CI definitions, project documentation, and preserved upstream attribution.
- Record standalone import validation and the unresolved hosted CI startup failure.
