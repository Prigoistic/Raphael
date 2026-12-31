# Raphael v2 website

A local interactive preview for the upcoming Mac app. The hero opens in Memory. Select the gold Backup retention diamond, follow Review cleanup into Codex and open Changes. Use ⌘ I to return to Memory. Drag nodes to rearrange them or select Tidy to restore the layout. Notes and simulated scan settings reset on reload. The background session is a simulation.
The CLI walkthrough follows the current project through locate, brief, recall and open. Its terminal output is abridged and fictional.

The animated handoff links the original Claude Code instruction, the memory graph and a Codex change. Project selection and simulated results carry across desktop, phones and iPad. On small screens use Inbox, Review and iPad to switch views. Device layouts, test output and connections are illustrative. The token comparison uses aggregate counts from an offline replay of past searches. See [measurement notes](../../docs/website.md#token-replay).
No private transcripts, running agent, mail integration or analytics are connected. The waitlist validates in the browser
and discards the address. Both the form and the animated result explicitly label the interaction as a preview.

Use Node.js 22 or later. No packages need installing.

```sh
cd apps/web
npm run check
npm test
npm run build
npm run preview
```

The server uses http://127.0.0.1:4763/ by default. Override PORT if needed.
Run npm run dev to build and serve, then rebuild after edits. Production settings
are in vercel.json. SITE_URL and BASE_PATH configure canonical URLs and subpaths.

## Layout

- index.html and valley.css define the responsive page.
- valley.mjs drives the companion devices, search, dialogs and agent list.
- desktop.mjs and desktop.css implement the desktop workspace and its responsive controls.
- memory-graph.mjs defines the sample graph, filters and aggregate replay metrics.
- projects.mjs holds the shared fixtures and matching rules.
- flowers.mjs draws the poppies and moves the engraved swallow as the page scrolls. Reduced motion shows the completed composition.
- scripts/build.mjs explicitly packages the active modules and assets into dist.
  Earlier painting and archive modules are retained as design history outside the bundle.

See [website notes](../../docs/website.md) and [credits](public/assets/CREDITS.md).
