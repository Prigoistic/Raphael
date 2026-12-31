# Website direction: the painting being painted

## Current direction · The Valley

The selected v2 page opens with the cobalt valley and a browser demo of the desktop Memory page in Raphael v2 revision 4520a2a. Selecting a node replaces the estimate panel with the inspector. The browser keeps demo notes and graph positions in memory. It never scans a visitor’s files. A single arch combines a photograph of Andrea Pozzo’s fresco, engraved Ionic capitals, ivy and a gilded swallow. The viewer looks back into the same valley as the poppies open. Three actions lead into the demo. The Roman terrace frames a linked mobile concept. Both phones scale to the body and active display ratios on sheet 1 of [Apple’s iPhone 18 Pro Max drawing](https://developer-mdn.apple.com/download/files/accessories/dimensional-drawings/iphone-18-pro-max.pdf#page=2). The tablet uses the landscape body and active display from [Apple’s 13-inch iPad Pro (M5) drawing](https://developer-mdn.apple.com/download/files/accessories/dimensional-drawings/ipad-pro-13-inch-m5.pdf#page=2). The desktop, phone and tablet previews use a shared 80% scale. Page headings and controls outside the previews retain their original size. The tablet is reduced by a further 10% within its grid column. At intermediate widths the tablet moves below the phones. At 700px and below a switcher shows one device at a time. The valley returns for the final invitation. Motion follows the scroll without holding it. See [artwork credits](../../apps/web/public/assets/CREDITS.md) for sources and licenses. The prior art direction below is historical.

The companion adapts the Graphite shell and Memory page in Raphael v2 revision 4520a2a. The first phone shows an inbox with project filters, the second shows a conversation with a cited decision and test action, and the iPad opens on Changes with a link to Memory. The project glyphs use the same path seed and mirrored pixel pattern as the app. Agent logos replace the native simplified glyphs at the owner’s request. The graph uses fictional data. The token charts show an offline search replay, synchronized by reply budget. The device layouts are responsive studies of the desktop interface. Source links retain the original authoring agent. The static agent marks identify recognized terminals. The accompanying line names Claude Code and Codex as the two searchable conversation sources. The handoff animation restarts on re-entry. The CLI walkthrough follows the same project, with abridged examples of v2 commands and a shortcut to the diff.

## Historical study


Approved in brainstorming on 2026-11-04. Supersedes the earlier paper-and-Geist direction.

## Idea

The whole page is one painting in progress. Every scene starts as bare linen and is
painted in front of the visitor in the order a Renaissance workshop used: a warm
ground (*imprimatura*), a red-earth drawing (*sinopia*), the forms blocked in
(*abbozzo*), colour stroke by stroke (*pittura*), and a final glaze (*velatura*).
Words are few. The name is written with a broad nib; headings write themselves in
ink, like a page in a diary that writes on its own.

Primary action: **Try the preview** (the fictional archive). Secondary action:
**Build on your Mac**, with the real source commands and private repository/SDK
requirements in the closing scene. No public installer, account, pricing,
testimonials, or invented claims.

## Scenes

| # | Id | Painted source | Words | Motion |
|---|----|----------------|-------|--------|
| 1 | `home` | Raphael, *School of Athens*, with a painted Roman tablet (*tabula ansata*) | Pen-written "Raphael"; "Find what you worked out with your agents, and where it came from."; Try the preview | Paints on load (about 11 s). Scroll held until the name is written; scrolling fast-forwards. |
| 2 | `narratio` | Matejko, *Stańczyk*, with a painted parchment sheet | Diary writes "Of the thought that was lost." and "You worked it out with your Agent weeks ago. You remember that it was said. You do not remember where." | Pinned for 260vh. Paints on entry (about 9 s, scroll pushes ahead). Writing starts once pinned and painted; scroll held while writing; scrolling fast-forwards. |
| 3 | `preview` | David, *Coronation of Napoleon*, darkened to candlelight | Diary heading "Find it again."; one line; the native app workspace, using fictional examples | Painted backdrop is sticky behind the content. Heading writes when the section reaches the top. |
| 4 | `questions` | Cabanel, *Fallen Angel*, shadowed on the text side | Diary heading "Before you begin."; six questions | As scene 3. |
| 5 | `close` | Supplied columns-and-clouds illustration | Diary heading "Pick up the thread."; Try the preview; source build; colophon | Paints on entry; heading writes; footer is plain text. |

Every diary heading follows the same rule: once it is on screen and its scene is
settled, scroll is held while it writes; any scroll attempt fast-forwards it (wheel
events in the first 450 ms after the hold are ignored to absorb trackpad momentum).

## Systems

- **Painter** (`painter.mjs`): loads a source image, composes it with scene decor
  (tablet, parchment, shadows) on a working canvas, and plans strokes for the five
  stages. Strokes follow image gradients (Hertzmann-style curved strokes) and are
  drawn with a bristle brush. Detail layers paint only where finer detail exists.
  Decor returns the rectangles it painted so HTML overlays are positioned from the
  same geometry at any aspect ratio.
- **Pen** (`pen.mjs`): the "Raphael" logotype as hand-authored centerline strokes
  in writing order, rendered as a fixed-angle broad nib (38°).
- **Scribe** (`scribe.mjs`): lays out any text in the EMS Allure single-stroke font
  and writes it with the same nib model, stroke by stroke, with word and line pauses
  and a wet ink bead at the tip.
- **Stage** (`stage.mjs`): one animation loop with a virtual clock, scroll hold and
  fast-forward, scene progress (time, scroll, or pinned), and triggers for the pen
  and scribe.
- **Product preview** (`app.mjs`, `preview-state.mjs`, `archive.mjs`): mirrors the native application’s one-query workspace, chrome, four sidebar filters, source picker, direct conversation reader, source sheet, and quick search. Its isolated example records never access the visitor’s files.

The real text of every written heading is in the DOM for search engines and screen
readers; the canvases are `aria-hidden`.

## Type and colour

- Text: Alegreya (roman and italic), self-hosted, SIL OFL.
- Handwriting: EMS Allure single-stroke SVG font, SIL OFL, rendered by the scribe.
- Logotype: hand-drawn pen strokes, no font.
- Display text is 0.65× the earlier sizes. Ink `#22140a`, bone `#efe4cf`, gold
  `#d2ae66`, vermilion `#9c2d1a`, umber `#140d08`.

## Motion and access

- `prefers-reduced-motion`: every scene shows its finished painting and text at
  once; scroll is never held.
- Keyboard: skip link, visible focus, the archive's existing arrow-key tabs and
  Cmd/Ctrl+K. Space, arrows, Page Up/Down, Home and End fast-forward while held.
- 390 px: decor switches to portrait geometry, the painter uses a smaller working
  canvas and stroke caps, and the archive stacks.
- Scroll is never held with `overflow: hidden` (it breaks sticky pinning); it is
  held by cancelling wheel, touch and key events and restoring the position.

## Assets and credit

Public-domain scans from Wikimedia Commons: *School of Athens* (Raphael,
1509–1511), *Stańczyk* (Jan Matejko, 1862), *The Coronation of Napoleon*
(Jacques-Louis David, 1805–1807), *Fallen Angel* (Alexandre Cabanel, 1847). The
columns-and-clouds illustration was supplied by the project owner. Fonts: Alegreya
and EMS Allure (SIL OFL, licences bundled). All are credited in the Art & credits
dialog and `apps/web/public/assets/CREDITS.md`.

## Verification

`npm run check`, `npm test`, `npm run build`; WebKit renders at 1440 and 390 px of
every scene's finished state and mid-stage frames; scripted checks of search,
filters, views, empty state, copy, dialogs, scroll hold/release with sticky scenes
in view; reduced-motion render.

## Native preview alignment — 2026-11-04

The painted scenes retain their art direction. The embedded product preview uses
the native app’s system typography, dark/light chrome, Roman monogram, and pane
hierarchy. Conversations is a filter, and selecting one immediately opens its
You / Agent messages in the same inspector. Memories and notes share one filter.
Source selection, Map/Timeline, cited copying, reader Find, Messages/More, Sources,
quick search and its notch launcher are interactive. Local-only file actions
explain their desktop behavior instead of requesting browser file access.
At narrow widths the same controls and panes stack; this is a responsive browser
preview, not a claim that the macOS app runs on phones.

## Editorial product layer — 2026-11-04

The five painted scenes and their handwriting remain the visual thesis. A quiet
floating chapter bar, numbered annotations, artwork captions, and a colophon give
visitors orientation. The workspace includes three guided fictional examples;
the source catalogue lives in that same chapter and explains actual coverage.
Privacy and current feature limits are stated without invented release claims.

`site.mjs` tracks visible chapter geometry, including Sources inside the longer
workspace. The mobile chapter menu is a native modal dialog. A deliberate Skip
painting action finishes the artwork and releases scrolling; reduced motion and
`#still` retain their original immediate behavior. The original preview's chrome,
filters and conversation reader stay intact.

## Returning arch and open masthead — 2026-11-04

The website mark is now an original SVG: nested arches and a returning thread.
The owner selected this architectural direction. It joins the idea of finding a
way back to the architecture in the paintings, without a letter monogram.
Header, chapter index, footer and favicon use the new symbol. The installed
native application preview keeps its actual artwork.

The full-width dark navigation frame is replaced by an open masthead. A compact
paper Explore / Menu control leaves the centre of each painting visible. Menu
opens a paper index on the right at desktop sizes and a full-height index on
phones; keyboard containment, Escape, current chapter and link dismissal remain.
The brand changes to dark ink over the closing sky, and returns to ivory over the
footer. The paintings and central handwritten title remain unchanged.
