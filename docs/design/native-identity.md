# Raphael native identity

The native mark is the returning arch from the website, stroked in ivory on a
vermilion tile that deepens to oxblood, with a soft top-left sheen and a hairline
edge, drawn to macOS icon proportions (824-point tile on a 1024 canvas). Below
64 pixels the stroke thickens and the shadow is dropped so the arch stays legible.
The accent is the tile's vermilion in light mode and a lighter coral in dark mode.
The name is set in Apple's New York serif (semibold) through
`RaphaelIdentity.wordmark(size:)`: the sidebar, the notch strip and About.
System surfaces, readable body typography, and categorical agent/message colours
remain functional.

The same mark is used by the application icon and workspace wordmark. A shared
pigment accent covers Search, Conversations, and Settings in light and dark mode.
The asset is code-native artwork generated with Core Graphics:
`apps/macos/scripts/generate_raphael_icon.swift`. Run it with an output asset-catalog
directory to recreate all ten macOS icon sizes and the in-app mark. 

![Raphael app icon](../../apps/macos/AgentSessions/Assets.xcassets/AppIcon.appiconset/icon_512x512.png)

The SwiftPM packager creates AppIcon.icns with the system iconutil, declares it
in Info.plist, and names the packaged process Raphael. The Xcode target/module and
historical scene identifier stay stable. Active loading, permission, settings,
and support copy belongs to Raphael. About and MIT license preserve attribution
to Agent Sessions; historical source conversations and upstream release records
are not rewritten. Crash reporting offers local export and Raphael’s issue
tracker; it does not address reports to the upstream maintainer.
