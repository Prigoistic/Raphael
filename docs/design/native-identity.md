# Raphael native identity

The app carries the website's workshop: a dark umber sidebar, bone and parchment
pages, ink type, gold for the name and vermilion for actions and matches. The
pigments live in one place, `apps/macos/AgentSessions/Utilities/SurfaceTokens.swift`
(`RaphaelPalette`, `Surface`, `RaphaelIdentity`). In dark appearance the pages
turn to deeper umbers, the text to bone and the vermilion lightens; the sidebar
stays umber in both.

The name is not set in a font. `RaphaelNib` draws the website's `RAPHAEL_STROKES`
centrelines (`apps/web/pen.mjs`) with the same fixed-angle broad nib as
`apps/web/scribe.mjs`: 38°, nib width 15, slant 0.18. `RaphaelWordmark` writes
it stroke by stroke once when the search window first appears, draws it at once
under Reduce Motion, and is static afterwards. It is used in the sidebar, the
notch strip and About.

The app icon is the name's first three strokes, the R, written in gold on an
umber tile (#2b1c12 to #140d08) inside a thin gold frame, drawn to macOS icon
proportions (824-point tile on a 1024 canvas). The nib thickens at 64 and 32
pixels, and the frame and shadow drop out at the smallest sizes so the R stays
legible. `apps/macos/scripts/generate_raphael_icon.swift` draws it with the same
`RaphaelNib` code; compile the two together and pass an asset-catalog directory
to recreate all ten icon sizes and the in-app mark:

    swiftc -parse-as-library AgentSessions/Utilities/RaphaelNib.swift \
      scripts/generate_raphael_icon.swift -o "$TMPDIR/raphael-icon"
    "$TMPDIR/raphael-icon" AgentSessions/Assets.xcassets

Titles, result rows and reader prose are set in Alegreya (SIL Open Font
Licence, `AgentSessions/Resources/Fonts`, registered for the process at launch
by `RaphaelType`). Toolbars, Settings controls and code stay in the system
fonts. The search window's detail pane shows the selected item's neighbourhood
from the shared graph above the reader, drawn like a sinopia underdrawing:
vermilion curved edges, ink-outlined nodes, italic labels.

![Raphael app icon](../../apps/macos/AgentSessions/Assets.xcassets/AppIcon.appiconset/icon_512x512.png)

The SwiftPM packager creates AppIcon.icns with the system iconutil, declares it
in Info.plist, and names the packaged process Raphael. The Xcode target/module and
historical scene identifier stay stable. Active loading, permission, settings,
and support copy belongs to Raphael. About and MIT license preserve attribution
to Agent Sessions; historical source conversations and upstream release records
are not rewritten. Crash reporting offers local export and Raphael’s issue
tracker; it does not address reports to the upstream maintainer.
