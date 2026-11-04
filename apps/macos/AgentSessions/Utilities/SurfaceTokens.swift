import SwiftUI
import AppKit

/// The window's surface ramp.
///
/// Light mode used to read as two apps stitched together: the session list sits on
/// `windowBackgroundColor` while the Session info inspector painted
/// `controlBackgroundColor` — pure white — beside it. Dark mode hid the mismatch
/// because every dark surface collapses toward the same near-black.
///
/// One rule fixes it: **the transcript is the only thing that gets a lifted
/// surface.** Everything that frames it — toolbars, session list, inspector,
/// identity strip — is chrome and shares one level.
///
/// The ramp is applied, not inverted, across themes. In light, paper is *lighter*
/// than the chrome; in dark, `textBackgroundColor` is *darker* than
/// `windowBackgroundColor`, so paper recedes instead of floating. A raised light
/// surface in a dark UI reads as a modal.
enum Surface {
    /// Level 0 — toolbars, session list, inspector, status and identity strips.
    static let chrome = Color(nsColor: .windowBackgroundColor)

    /// Level 1 — the transcript body. The only lifted surface in the window.
    static let paper = Color(nsColor: .textBackgroundColor)

    /// Hairline between two Level 0 regions.
    static let hairline = Color(nsColor: .separatorColor)
}

/// Presentation context for the full reader embedded in Raphael's shared inspector.
private struct EmbeddedConversationReaderKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var embeddedConversationReader: Bool {
        get { self[EmbeddedConversationReaderKey.self] }
        set { self[EmbeddedConversationReaderKey.self] = newValue }
    }
}

/// A restrained pigment accent shared by Raphael's workspace and settings.
/// Provider/message colours continue to identify their original sources and roles.
enum RaphaelIdentity {
    static let accent = Color(nsColor: NSColor(name: "RaphaelAccent") { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor(srgbRed: 0.83, green: 0.59, blue: 0.47, alpha: 1)
        }
        return NSColor(srgbRed: 0.44, green: 0.18, blue: 0.21, alpha: 1)
    })
}

private struct QuickSearchFocusRequestKey: EnvironmentKey {
    static let defaultValue: UInt64 = 0
}

extension EnvironmentValues {
    var quickSearchFocusRequest: UInt64 {
        get { self[QuickSearchFocusRequestKey.self] }
        set { self[QuickSearchFocusRequestKey.self] = newValue }
    }
}
