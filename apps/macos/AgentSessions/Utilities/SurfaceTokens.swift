import SwiftUI
import AppKit

/// Raphael is dark only. One graphite ramp: surfaces step up from the sidebar to raised
/// controls, text comes in three roles, and hairlines are the primary text at 8%.
enum Graphite {
    static let deepest = NSColor(hex: 0x0f0f10)
    static let window = NSColor(hex: 0x141415)
    static let card = NSColor(hex: 0x19191b)
    static let raised = NSColor(hex: 0x232325)
    static let selectedSegment = NSColor(hex: 0x38383b)
    static let primary = NSColor(hex: 0xededed)
    static let secondary = NSColor(hex: 0xa1a1a6)
    static let muted = NSColor(hex: 0x85858b)
    static let hairline = primary.withAlphaComponent(0.08)
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }
}

enum Surface {
    /// The sidebar and the graph's card.
    static let deepest = Color(nsColor: Graphite.deepest)
    static let window = Color(nsColor: Graphite.window)
    static let card = Color(nsColor: Graphite.card)
    /// Inputs, the active row and secondary buttons.
    static let raised = Color(nsColor: Graphite.raised)
    static let hairline = Color(nsColor: Graphite.hairline)
}

enum Ink {
    static let primary = Color(nsColor: Graphite.primary)
    static let secondary = Color(nsColor: Graphite.secondary)
    static let muted = Color(nsColor: Graphite.muted)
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

enum RaphaelIdentity {
    /// Raphael green, used rarely: the active field, the selection edge, matched words,
    /// the selected segment, the current graph node and keyboard focus.
    static let accentNS = NSColor(hex: 0x3fae86)
    static let accent = Color(nsColor: accentNS)
    /// A matched word sits on the accent at 24%.
    static let matchNS = accentNS.withAlphaComponent(0.24)

    /// One colour per agent, for the small dots and graph nodes only.
    /// Accepts an agent key (`claude`) or a source label (`Claude Code`).
    static func agentColor(_ name: String) -> Color { Color(nsColor: agentColorNS(name)) }

    static func agentColorNS(_ name: String) -> NSColor {
        let key = name.lowercased()
        if key.contains("claude") { return NSColor(hex: 0xe8915a) }
        if key.contains("codex") { return NSColor(hex: 0x6cb8ff) }
        if key.contains("cursor") { return NSColor(hex: 0xe07a9a) }
        if key.contains("grok") { return NSColor(hex: 0xc9c3a3) }
        if key.contains("opencode") { return NSColor(hex: 0x9d8cf0) }
        if key.contains("gemini") { return NSColor(hex: 0x6cc9c0) }
        if key.contains("copilot") { return NSColor(hex: 0xb7a0e0) }
        return Graphite.secondary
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
