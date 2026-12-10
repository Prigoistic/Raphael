# Raphael native identity

Raphael finds what you worked out with your coding agents and where it came
from, and hands it to the next agent. The app should feel exact, unhurried and
archival. It is dark only: `AgentSessionsApp` sets the application appearance
to dark at launch and there is no light theme.

## Tokens

Every colour lives in `apps/macos/AgentSessions/Utilities/SurfaceTokens.swift`.

- Surfaces, one graphite ramp (`Graphite`, `Surface`): deepest #0f0f10 for the
  sidebar and graph cards, window #141415, card #19191b, raised #232325 for
  inputs and the active row. Hairlines are primary text at 8%.
- Text (`Ink`): primary #ededed, secondary #a1a1a6, muted #85858b.
- Accent, Raphael green #3fae86 (`RaphaelIdentity.accent`), used rarely: the
  focused search field, the selected result's leading edge, matched words (the
  accent at 24% behind the word), the selected segment, the ring around the
  current node in a graph, and keyboard focus. Links and buttons are not green.
  The primary button is #ededed with #141415 text; the secondary button is the
  raised surface with a hairline.
- Agent colours are data, never chrome: 6 pt dots and graph nodes only, from
  `RaphaelIdentity.agentColor` (Claude Code #e8915a, Codex #6cb8ff, Cursor
  #e07a9a, notes #a1a1a6).
- Gold #d4b06a appears only in the wing.

Type is the system font: 400 and 500 weights, sentence case, no italic and no
tracked capitals. SF Mono sets source lines, counts and paths.

## Signature

Every result row and every assistant turn ends with a muted mono source line,
for example `codex/2026/12/08 · line 42`. `SourceLine` builds it from the
session's file path, agent and folder. The line number comes from the event's
record index in the session file and is shown only for agents whose event IDs
carry it (Codex, Claude Code, Cursor); otherwise the line names the path alone.
Nothing is shown that the index does not hold.

## The one rich moment

The inspector's Connections card is the screen's only rich element: the local
neighbourhood from the shared graph on the deepest surface, edges from the
current item brighter than the rest, nodes in their agent colours, the project
white and the current item ringed in the accent. It draws in once (instantly
with Reduce Motion) and is static afterwards. The full Graph view uses the same
drawing.

## Mark and icon

The mark is the archangel's wing in flat gold on a #1c1c1e rounded tile with a
1 px white inner hairline at 10%, with no gradient or shine. At 24 px and below
a simplified two-curve blade replaces the feathered wing. `RaphaelWing` holds
the path; `RaphaelMark` draws it in the app and `RaphaelBrand` sets it beside
"Raphael" in the system font (sidebar, notch strip, About).
`apps/macos/scripts/generate_raphael_icon.swift` draws the ten icon sizes and
the in-app mark from the same path:

    swiftc -parse-as-library AgentSessions/Utilities/RaphaelWing.swift \
      scripts/generate_raphael_icon.swift -o "$TMPDIR/raphael-icon"
    "$TMPDIR/raphael-icon" AgentSessions/Assets.xcassets

![Raphael app icon](../../apps/macos/AgentSessions/Assets.xcassets/AppIcon.appiconset/icon_512x512.png)

The SwiftPM packager creates AppIcon.icns with the system iconutil, declares it
in Info.plist, and names the packaged process Raphael. The Xcode target/module and
historical scene identifier stay stable. Active loading, permission, settings,
and support copy belongs to Raphael. About and MIT license preserve attribution
to Agent Sessions; historical source conversations and upstream release records
are not rewritten. Crash reporting offers local export and Raphael’s issue
tracker; it does not address reports to the upstream maintainer.
