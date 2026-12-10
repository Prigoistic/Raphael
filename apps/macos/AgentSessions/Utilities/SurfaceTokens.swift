import SwiftUI
import AppKit

/// Raphael's workshop pigments, taken from the website. Every surface and text
/// colour in the app resolves from these.
enum RaphaelPalette {
    static let umber = NSColor(hex: 0x140d08)
    static let ink = NSColor(hex: 0x22140a)
    static let inkSoft = NSColor(hex: 0x5a4330)
    static let bone = NSColor(hex: 0xefe4cf)
    static let parchment = NSColor(hex: 0xe8dabb)
    static let gold = NSColor(hex: 0xd2ae66)
    static let vermilion = NSColor(hex: 0x9c2d1a)

    static let darkUmber = NSColor(hex: 0x0e0906)
    static let darkList = NSColor(hex: 0x1a110b)
    static let darkPaper = NSColor(hex: 0x21160e)
    static let boneSoft = NSColor(hex: 0xb9a487)
    static let lightVermilion = NSColor(hex: 0xd9684b)

    /// Light appearance gets `light`; dark appearance keeps the identity with `dark`.
    static func dynamic(_ name: String, light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: NSColor.Name(name)) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }
}

/// The window's surfaces: an umber sidebar, a bone result list and parchment for
/// whatever is being read. In dark appearance the same order holds in umbers.
enum Surface {
    static let sidebarNS = RaphaelPalette.dynamic("RaphaelSidebar", light: RaphaelPalette.umber, dark: RaphaelPalette.darkUmber)
    static let listNS = RaphaelPalette.dynamic("RaphaelList", light: RaphaelPalette.bone, dark: RaphaelPalette.darkList)
    static let paperNS = RaphaelPalette.dynamic("RaphaelPaper", light: RaphaelPalette.parchment, dark: RaphaelPalette.darkPaper)
    static let inkNS = RaphaelPalette.dynamic("RaphaelInk", light: RaphaelPalette.ink, dark: RaphaelPalette.bone)
    static let inkSoftNS = RaphaelPalette.dynamic("RaphaelInkSoft", light: RaphaelPalette.inkSoft, dark: RaphaelPalette.boneSoft)

    static let sidebar = Color(nsColor: sidebarNS)
    static let list = Color(nsColor: listNS)
    static let paper = Color(nsColor: paperNS)
    /// Controls that belong to the page being read sit on the page itself.
    static let chrome = paper
    static let ink = Color(nsColor: inkNS)
    static let inkSoft = Color(nsColor: inkSoftNS)
    static let hairline = ink.opacity(0.13)
    /// Text on the umber sidebar, in either appearance.
    static let sidebarText = Color(nsColor: RaphaelPalette.bone)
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
    static let accentNS = RaphaelPalette.dynamic("RaphaelAccent", light: RaphaelPalette.vermilion, dark: RaphaelPalette.lightVermilion)
    /// Vermilion: user turns, actions, the selection rule.
    static let accent = Color(nsColor: accentNS)
    /// Gold: the name, the mark and the selected row's wash.
    static let gold = Color(nsColor: RaphaelPalette.gold)

    /// One colour per agent, shared by result rows, the sidebar and the graph.
    /// Accepts an agent key (`claude`) or a source label (`Claude Code`).
    static func agentColor(_ name: String) -> Color {
        let key = name.lowercased()
        if key.contains("claude") { return Color(nsColor: NSColor(hex: 0xd97757)) }
        if key.contains("codex") { return Color(nsColor: NSColor(hex: 0x10a37f)) }
        if key.contains("cursor") { return Color(nsColor: NSColor(hex: 0x7c6cf0)) }
        if key.contains("grok") { return Surface.ink }
        if key.contains("opencode") { return Color(nsColor: NSColor(hex: 0x4f7fc4)) }
        if key.contains("gemini") { return Color(nsColor: NSColor(hex: 0x3f9fb0)) }
        return Color(nsColor: NSColor(hex: 0x8a7a62))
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
