# Painted website implementation plan

> For agentic workers: execute task by task; steps use `- [ ]` tracking.

**Goal:** Replace `apps/web` with the painted, self-writing site in
`docs/design/website-direction.md`.

**Architecture:** Static HTML + ES modules. `painter.mjs` plans and draws brush
strokes per scene; `pen.mjs` and `scribe.mjs` render nib writing; `stage.mjs` owns
the loop, virtual clock, scroll hold and triggers; `app.mjs` keeps the archive demo.
Reference implementations: `.superpowers/brainstorm/38316-1793729868/content/specimen-hero.html`
(painter, pen, scribe, lock) and `/tmp/spec/scribe.js`.

**Tech stack:** Vanilla JS modules, Canvas 2D, SVG filters, Node 22 test runner.

## Global constraints

- No runtime dependencies, no remote fonts, no analytics (apps/web/AGENTS.md).
- Archive data stays fictional; no invented downloads, testimonials or figures.
- Preserve artwork and font attribution; bundle OFL licences.
- Reduced motion shows finished state; keyboard, visible focus, 390 px layout.
- Never hold scroll with `overflow: hidden`.
- Minimal comments; one responsibility per module.
- Commits only with the user's authorization.

## File map

| File | Responsibility |
|---|---|
| `apps/web/painter.mjs` | `rng`, `blur`, `luminance`, `gradient`, `planStrokes(src,w,h,raw,opts)`, `stageIndex(p)`, `Painting`, `DECOR` (returns overlay rects) |
| `apps/web/pen.mjs` | `RAPHAEL_STROKES`, `Pen` |
| `apps/web/scribe.mjs` | `parseStrokeFont(svgText, DOMParser)`, `smooth`, `layoutWords(words, maxWidth, space)`, `Scribe` |
| `apps/web/stage.mjs` | virtual clock, `hold/release`, scene registry, progress modes, triggers |
| `apps/web/app.mjs` | archive demo, dialogs, Cmd/Ctrl+K (nav/menu/reveal code removed) |
| `apps/web/index.html` | five scenes, archive markup, dialogs |
| `apps/web/styles.css` | tokens, scenes, overlays, archive folio, dialogs, 404 |
| `apps/web/public/assets/*` | paintings, Alegreya, EMS Allure, licences, credits, social preview |
| `apps/web/scripts/build.mjs`, `serve.mjs`, `package.json` | copy new modules; MIME for new assets; checks |
| `apps/web/tests/painter.test.mjs`, `scribe.test.mjs` | pure function tests |
| docs: `docs/website.md`, `apps/web/README.md`, `CHANGELOG.md` | user-visible change notes |

## Tasks

### Task 1: Assets
- [ ] Download public-domain scans (1600 px) for Athens, Stańczyk, Coronation, Fallen Angel into `public/assets/paintings/` as JPEG q82; copy the columns illustration from the owner's Desktop.
- [ ] Download Alegreya roman/italic variable TTF and OFL from google/fonts; copy `EMSAllure.svg` with an OFL note.
- [ ] Remove Geist and `school-of-athens.webp`; rewrite `CREDITS.md`.
- [ ] Verify: files exist, sizes sane, `file` reports JPEG/TTF/SVG.

### Task 2: Painter module + tests
- [ ] Write `tests/painter.test.mjs`: `rng` deterministic; `blur` preserves a flat image and mean; `gradient` sign on a ramp; `stageIndex` maps 0, .05, .3, .99, 1 to stages 0,0,2,3,4; `planStrokes` on a 64×40 synthetic image returns five stage lists, non-empty, deterministic for one seed.
- [ ] Run `npm test` → fails (module missing).
- [ ] Port planner/brush/Painting from the specimen into `painter.mjs` with exported pure functions; DECOR functions return `{ rects: { name: [x,y,w,h] in 0..1 } }`; portrait variants when `h > w`.
- [ ] `npm test` passes.

### Task 3: Pen and scribe modules + tests
- [ ] Write `tests/scribe.test.mjs`: `parseStrokeFont` (with a tiny SVG and a minimal DOMParser shim built from regex) yields glyph advances and strokes with y flipped later; `smooth` keeps endpoints and adds points; `layoutWords` wraps at max width and never returns an empty line.
- [ ] Implement `scribe.mjs` (`Scribe.write(text, { clock, onDone, instant })`) and `pen.mjs` (`Pen.write(instant, clock, onDone)`), ported from the specimen.
- [ ] `npm test` passes.

### Task 4: Stage orchestration
- [ ] Implement `stage.mjs`: `createStage({ reduced })` with `clock()`, `hold({ toTop, hurry })`, `release()`, `register(scene)`; progress modes `time`, `pinned`, `backdrop`; writing triggers gated on scene settled; 450 ms momentum guard; `scrollRestoration = "manual"`.
- [ ] Verify in WebKit: holding keeps a sticky scene at top 0 while scrolled into its pin.

### Task 5: Markup, styles, archive restyle
- [ ] Rewrite `index.html` with the five scenes and copy from the spec, archive markup preserving every id/class `app.mjs` uses, dialogs with updated credits, skip link, meta tags.
- [ ] Rewrite `styles.css`; archive as parchment folio on the dark painted backdrop; 390 px stacking.
- [ ] Trim `app.mjs` (remove menu, reveal and nav observers); keep search, filters, views, copy, dialogs, Cmd/Ctrl+K.
- [ ] Restyle `404.html`.

### Task 6: Build, checks, docs
- [ ] `build.mjs` copies `painter.mjs pen.mjs scribe.mjs stage.mjs`; `serve.mjs` adds no new MIME needs (ttf/svg/jpg present); `package.json` check covers new modules.
- [ ] Generate `social-preview.jpg` from a rendered final hero.
- [ ] Update `docs/website.md`, `apps/web/README.md`, `CHANGELOG.md`.
- [ ] Run `npm run check && npm test && npm run build`.

### Task 7: Rendered verification
- [ ] Serve `dist`; WebKit renders at 1440×900 and 390×844: each scene finished (`#p=1&fixed=1`), mid-stage frames, reduced motion.
- [ ] Scripted: search "local", filter Memories, Map/Timeline, empty query "zzz" + reset, copy status, open/close each dialog, FAQ open, no horizontal overflow at 390 px, hold/release keeps scenes in view.
- [ ] Fix anything found; re-run Task 6 checks.
