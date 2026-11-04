# Raphael website

A single landing page that paints itself. Each scene is a public domain painting
repainted live, stroke by stroke (ground, red-earth drawing, blocking in, colour,
glaze). The name is written with a broad nib and headings write themselves in a
single-stroke hand. It includes an interactive fictional archive, is separate from
the native macOS application, and never accesses a visitor's files.

## Develop

Node.js 22 or later is required. There are no package dependencies to install.

```bash
cd apps/web
npm run dev
# http://127.0.0.1:4763
```

After changing source files, rebuild with `npm run build` and reload the preview.
Override the local port with `PORT=4764 npm run dev`.

```bash
npm run check
npm test
npm run build
npm run preview
```

## Deploy

Live: [raphael-henna.vercel.app](https://raphael-henna.vercel.app).
The separate Vercel project is `raphael`; its local link is ignored by Git.

```bash
vercel link --project raphael
vercel deploy --prod
```

The build produces `apps/web/dist`, ready for a static host. It contains the page,
CSS, browser modules, assets, a real 404 page, and robots metadata. The included
Node server is a local preview server, bound to loopback by design.

Set the actual public site URL during the production build to generate absolute
social/canonical URLs and a sitemap. Set `BASE_PATH` when hosting under a subpath.

```bash
SITE_URL=https://your-domain.example npm run build
# Example of a project subpath:
SITE_URL=https://your-host.example/Raphael/ npm run build
```

Vercel builds this module with `vercel.json` and serves `dist`. Its production URL
automatically supplies canonical/social URLs unless `SITE_URL` overrides it.
No custom domain or paid subscription is configured.
No analytics, user account, email collection, or network search API is present.

## Structure

```text
index.html              Five scenes, archive, FAQ and information dialogs
styles.css              Tokens, painted scenes, native workspace and responsive layouts
main.mjs                Entry point
site.mjs                Open masthead, chapter index, surface contrast and motion control
stage.mjs               Animation loop, scroll hold and fast-forward, scene triggers
painter.mjs             Stroke planning, bristle brush and scene decor
pen.mjs                 Pen-stroke Raphael logotype
scribe.mjs              Single-stroke font parsing and self-writing
app.mjs                 Native-style workspace, reader, source sheet and quick search
preview-state.mjs       Shared query/filter/selection and conversation-message state
archive.mjs             Fictional records, keyword search, cited excerpts
public/assets/          Paintings, fonts, social preview, favicon and credits
scripts/                Static build and local preview server
tests/                  Painter, scribe, search, deployment and server checks
```

Append `#still` to the URL to see every scene finished at once (the same view that
reduced motion users get).

See [identity](../../docs/design/identity.md),
[design direction](../../docs/design/website-direction.md) and
[website validation](../../docs/website.md). Artwork and font credits are in
`public/assets/CREDITS.md`, with the font licences in `public/assets/fonts/`.
