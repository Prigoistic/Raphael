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
            return NSColor(srgbRed: 0.91, green: 0.42, blue: 0.31, alpha: 1)
        }
        return NSColor(srgbRed: 0.70, green: 0.21, blue: 0.12, alpha: 1)
    })

    /// The name set in Apple's New York serif, used wherever the app names itself.
    static func wordmark(size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    /// One colour per agent, shared by result rows, the sidebar and the graph.
    /// Accepts an agent key (`claude`) or a source label (`Claude Code`).
    static func agentColor(_ name: String) -> Color {
        let key = name.lowercased()
        if key.contains("claude") { return Color(red: 0.85, green: 0.47, blue: 0.34) }
        if key.contains("codex") { return Color(red: 0.06, green: 0.64, blue: 0.50) }
        if key.contains("cursor") { return .indigo }
        if key.contains("grok") { return Color(nsColor: .labelColor) }
        if key.contains("opencode") { return .blue }
        if key.contains("gemini") { return .cyan }
        return Color(nsColor: .systemGray)
    }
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
