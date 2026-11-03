# Website

The single-page Raphael introduction and interactive example archive live in
[`apps/web`](../apps/web). The site uses static HTML, CSS, and browser modules.
It has no third-party runtime dependencies, analytics, forms, or remote font calls.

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

The repository's CI builds and checks the site; it does not deploy it. No public
domain or hosting project is configured by this change, and repository visibility
is not changed. Keep deployment credentials outside source control.

## Verification

- `npm run check`: syntax checks for browser and build/server modules.
- `npm test`: search ranking, phrase/AND matching, filters, literal query handling,
  chronology, context citations, deployment paths, and HTTP server behaviour.
- `npm run build`: produces the complete static site and local artwork/font assets.
- Browser checks at 1440 and 390 pixels: loaded artwork and font, no horizontal
  overflow, visible primary action, search, filters, map selection, timeline,
  empty-state recovery, citation copying, FAQ, privacy, and mobile menu dismissal.
  In all desktop views, panels scroll inside the preview and stay above the footer;
  the copy action remains inside the source panel. The stacked mobile panels and
  source labels also remain contained.

Rendered references: [desktop](images/website-desktop.jpg) and
[mobile](images/website-mobile.jpg), plus the
[interactive preview](images/website-preview.jpg).

These checks qualify the website preview, not the full native application.
See the [visual direction](design/website-direction.md) for how the supplied art
references informed the design and the [web module README](../apps/web/README.md)
for build details.
