# Website

Live site: **[raphael-henna.vercel.app](https://raphael-henna.vercel.app)**.
Direct product preview: [Open the example archive](https://raphael-henna.vercel.app/#preview).

The Raphael introduction and interactive example archive live in
[`apps/web`](../apps/web). Each scene is a public domain painting repainted live in
the browser, stroke by stroke, in the order of a Renaissance workshop; the name is
written with a pen and headings write themselves. The site uses static HTML, CSS,
and browser modules, with no third-party runtime dependencies, analytics, forms, or
remote font calls.

## Build commands on the landing page

The closing scene includes copyable `git clone`, `cd Raphael`, and
`make build-local` commands, with a direct link from the opening. These build the
native development app using the existing SwiftPM script. Access to the private
GitHub repository, Python 3, and Swift with a compatible Apple SDK are required.
The script prints its new `.local/apps` output path; it does not replace the
running app. There is no published npm package or public installer.

## Develop

Requires Node.js 22 or later:

```bash
make web-check
make web-preview
```

The preview listens on `http://127.0.0.1:4763`. Set `PORT` if that port is already
in use. Changes require a rebuild and browser refresh; there is no hidden watcher.

```bash
make web-build
cd apps/web
npm run preview
```

Build output is `apps/web/dist`, excluded from Git. The build refuses to replace
an unrecognised nonempty output directory. The server binds to loopback and serves
only the generated site, with a branded 404 and path containment checks.

## Deploy

Upload the generated `apps/web/dist` directory to a static host. At build time set
`SITE_URL` to the actual public URL, including any project subpath. This adds the
canonical URL, absolute sharing image URL, and sitemap. `BASE_PATH` can explicitly
set the return path and asset paths on the 404 page. Configure the host to serve
`404.html` with HTTP status 404, rather than returning the homepage for unknown
routes. Use HTTPS for clipboard access outside localhost.

The production project is `raphael` in Vercel, linked only from `apps/web`.
`vercel.json` selects the static build and `dist` output and adds response headers.
Vercel's production URL supplies canonical/social URLs and sitemap metadata at
build time; an explicit `SITE_URL` takes precedence for a future custom domain.

```bash
cd apps/web
vercel link --project raphael
vercel deploy --prod
```

Local linkage and credentials are ignored by Git and excluded from uploads.
The repository's CI checks the site; deployment currently uses the CLI rather
than an automatic Git integration. The native application/private archive is
not hosted by this site. No custom domain, domain purchase, or paid upgrade was
made, and `prigoistic.me` was not attached to this project.

## Verification

- `npm run check`: syntax checks for browser and build/server modules.
- `npm test`: search ranking, phrase/AND matching, filters, literal query handling,
  chronology, context citations, deployment paths, HTTP server behaviour, stroke
  planning, workshop stages, stroke-font parsing, smoothing, and line wrapping.
- `npm run build`: produces the complete static site and local painting/font assets.
- Rendered checks at 1440 and 390 pixels with `#still` (finished paintings): every
  scene, search, filters, map selection, timeline, empty-state recovery, citation
  copying, FAQ, dialogs, and no horizontal overflow.
- Live checks in a Chromium build: frame rate while painting, scroll held during the
  opening and while a heading writes, scrolling fast-forwards the writing, pinned
  scenes stay in view while held, and reduced motion shows finished scenes at once.

Rendered references: [desktop](images/website-desktop.jpg) and
[mobile](images/website-mobile.jpg), plus the
[interactive preview](images/website-preview.jpg) and
[source catalogue](images/website-sources.jpg) and
[paper chapter index](images/website-navigation.jpg).

These checks qualify the website preview, not the full native application.
See the [design direction](design/website-direction.md) for the painting, pen, and
self-writing systems and the [web module README](../apps/web/README.md)
for build details.

## Production qualification — 2026-11-04

The full required `make check` passed, including the native focused checks and
18 website cases (two new stage navigation regressions, no removed tests).
The repository checker now validates the current Alegreya/EMS Allure licences
and handles intentionally removed tracked website assets in a dirty checkout.

Public anonymous HTTPS checks returned 200 for the page, script, painting,
stroke font, robots and sitemap. The page has the production canonical URL and
CSP header; an unknown route returns the branded page with HTTP 404. Live checks
covered query/type filtering, source-map membership, keyboard tab navigation,
timeline, empty-state recovery, cited clipboard copying, privacy/credit dialogs,
FAQ, and the preview CTA. Layouts at 1440 and 390 px had no horizontal overflow.
The normal opening animation and the finished `#still` view were inspected.
Production screenshots below use that finished view.

A fresh `#preview` load previously jumped to the opening and held scrolling.
It now explicitly reaches the requested section; hash navigation releases an
active hold. A failed painting also exposes the original art and real headings.
These are website checks, not notarization or distribution qualification for the
native app. Its public download remains unavailable.

## Native preview alignment — 2026-11-04

The web widget was compared with the running native app and rebuilt around its
actual layout: identity/search rows, library and source filters, result pane,
source inspector, and footer. The preview uses the native monogram and system
font treatment; the surrounding painted page stays unchanged. The sample data
now includes a title-only Cursor record, and copying that record is disabled.
A single query/filter state replaces the old independent web-only filter strip.
Conversation messages render directly in the inspector with You / Agent roles,
Messages, Find, More, Copy with source, and Reveal file. Sources and appearance
open their sheets; quick search and the notch launcher hand off into the same
workspace. Folder/file actions explain the native behavior using example paths.

The website now passes 26 tests: the previous 18 remain, plus eight checks for
shared filters, selection, note grouping, quick handoff, original messages,
metadata-only evidence, and keyboard bounds. Live browser checks cover these
flows and the new controls at desktop and 390 px. Private sessions and native
screenshots are never used as public preview data.

## Source build handoff — 2026-11-04

The opening links to copyable source commands in the closing scene. The download
FAQ and build guide state the private repository access and compatible SDK
requirements. Clipboard behavior was verified by pasting the copied commands
into the preview search field; desktop and 390 px layouts were inspected without
horizontal overflow or clipped build instructions.

`make check` passed (40 memory checks, runtime identity/configuration, two Cursor
CLI checks, 12 local-source checks, presence integration, catalogs, and all 26
website tests/build). `make preview` passed 39 behavior checks and rendered nine
native fixture views. Full Xcode/XCTest and a signed public release remain
outside this local qualification. Deployment continues through the linked Vercel
CLI project; pushing GitHub alone does not trigger a deployment.

## Editorial product refinements — 2026-11-04

The chapter bar links the story, workspace, source catalogue, questions and build.
Its active state follows the visible section, including the nested catalogue;
mobile navigation uses a modal with Escape, focus containment and link dismissal.
Numbered workflow notes and artwork plates connect the product to its painting
setting. Guided example buttons select fictional sources in the unchanged native
preview. The catalogue, six questions and footer explain coverage, privacy,
current keyword retrieval and the private source build.

Skip painting finishes all scenes and releases the scroll hold, including when
chosen while writing. The geometry selector and explicit still mode have focused
regression checks alongside the existing site suite. Public screenshots continue
to use fictional data only.

Verification for this refinement: all 29 website tests passed, including nested
chapter selection, direct source links and releasing active painting holds. The
site passed module checks, the production build and repository boundary checks.
Live browser checks covered active chapters, guided original-source handoff,
mobile Tab / Shift-Tab focus containment, Escape, menu link dismissal, FAQ,
privacy, build layout, and finishing all five scenes during the opening hold.
Desktop and 390 px layouts were inspected without horizontal overflow. The pinned
story keeps its viewport alignment; normal painting and handwriting remain.

## Symbolic website identity and navigation — 2026-11-04

The website now uses the returning-arch SVG chosen by the owner; its geometry
and shipped surfaces are documented in [identity](design/identity.md). The header is
an open masthead with an Explore action and a Menu button. Its paper chapter
index works on desktop and mobile and retains keyboard focus handling. Brand
contrast follows the actual artwork underneath, including the dark footer after
the closing sky. This website identity change does not claim a native app release.

This navigation pass passed all 29 website tests, module/build checks and the
repository boundary check. Browser verification covered desktop and 320/390 px
layouts, Tab and Shift-Tab containment, Escape, current chapter selection, source
link dismissal, the Explore handoff, and dark-ink contrast over the closing sky.
Both SVG assets parse as XML. No browser errors appeared during these checks.
See the [paper navigation index](images/website-navigation.jpg).
