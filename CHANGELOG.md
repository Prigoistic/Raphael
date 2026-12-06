# Changelog

## Unreleased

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

Full native application qualification, semantic retrieval, and agent access remain in progress.
