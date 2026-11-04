# Raphael native identity

The native mark is a Roman serif R on an oxblood seal with an ivory letter and
fine ochre keyline. Its restrained palette follows the Renaissance references
without placing paintings behind working controls. System surfaces, readable
body typography, and categorical agent/message colours remain functional.

The same mark is used by the application icon and workspace wordmark. A shared
pigment accent covers Search, Conversations, and Settings in light and dark mode.
The asset is code-native artwork generated with Core Graphics and Core Text:
`apps/macos/scripts/generate_raphael_icon.swift`. Run it with an output asset-catalog
directory to recreate all ten macOS icon sizes and the in-app mark. It rasterizes
the system Baskerville font; it does not bundle a font file.

![Raphael monogram](../../apps/macos/AgentSessions/Assets.xcassets/AppIcon.appiconset/icon_512x512.png)

The SwiftPM packager creates AppIcon.icns with the system iconutil, declares it
in Info.plist, and names the packaged process Raphael. The Xcode target/module and
historical scene identifier stay stable. Active loading, permission, settings,
and support copy belongs to Raphael. About and MIT license preserve attribution
to Agent Sessions; historical source conversations and upstream release records
are not rewritten. Crash reporting offers local export and Raphael’s issue
tracker; it does not address reports to the upstream maintainer.
