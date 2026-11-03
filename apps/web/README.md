# Raphael website

A single, editorial landing page with artwork from the supplied School of Athens
reference and an interactive fictional archive. It is separate from the native
macOS application and never accesses a visitor's files.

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

No public host, domain, subscription, or account is provisioned by this code.
No analytics, user account, email collection, or network search API is present.

## Structure

```text
index.html              Single page, FAQ and information dialogs
styles.css              Shared visual tokens and responsive layouts
app.mjs                 Accessible UI state and interactions
archive.mjs             Fictional records, keyword search, cited excerpts
public/assets/          Artwork, font, social preview, favicon and credits
scripts/                Static build and local preview server
tests/                  Search, deployment and server boundary checks
```

See [design direction](../../docs/design/website-direction.md) and
[website validation](../../docs/website.md). Artwork and font credits are included
in `public/assets/CREDITS.md`, with the Geist license alongside its font.
