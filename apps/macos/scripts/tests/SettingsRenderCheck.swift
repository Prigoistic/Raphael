import SwiftUI
import AppKit
@testable import AgentSessions

/// Renders the real Settings window from the local build's testable module.
/// Its defaults live in this executable's own domain, removed on exit.
@main
struct SettingsRenderCheck {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            let domain = ProcessInfo.processInfo.processName
            defer { UserDefaults.standard.removePersistentDomain(forName: domain) }
            do { try await render(); exit(0) }
            catch { fputs("Settings render failed: \(error)\n", stderr); exit(1) }
        }
        app.run()
    }

    struct Failure: Error, CustomStringConvertible { let description: String }

    @MainActor
    static func render() async throws {
        let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/settings-render")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let sidebar = PreferencesTab.generalSidebarTabs + PreferencesTab.sidebarAgentTabs
        guard Set(sidebar).count == sidebar.count, sidebar.contains(.about), !sidebar.contains(.droidCLI) else {
            throw Failure(description: "Sidebar must list each pane once, include About, and keep Droid hidden")
        }
        let icon = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../AgentSessions/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")
        NSApp.applicationIconImage = NSImage(contentsOf: icon)
        let indexer = SessionIndexer()
        let updater = UpdaterController()
        let panes: [PreferencesTab] = [.general, .localAPI, .agentCockpit, .unified, .advanced, .codexCLI, .kimi, .opencode, .about]
        var rendered: [String: Data] = [:]
        do {
            for pane in panes {
                UserDefaults.standard.set(pane.rawValue, forKey: PreferencesKey.lastSelectedTab)
                let host = NSHostingView(rootView: PreferencesView(initialTab: pane)
                    .environmentObject(indexer)
                    .environmentObject(indexer.columnVisibility)
                    .environmentObject(updater)
                    .environment(\.controlActiveState, .key))
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 520),
                                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: .darkAqua)
                window.contentView = host
                try await Task.sleep(nanoseconds: 700_000_000)
                let name = pane.rawValue
                let top = try snapshot(host, pane)
                try requireGraphite(top, name)
                if let duplicate = rendered.first(where: { $0.value == top })?.key {
                    throw Failure(description: "\(name) rendered identically to \(duplicate)")
                }
                rendered[name] = top
                try top.write(to: output.appendingPathComponent("\(name).png"))
                if let form = scrollViews(in: host).max(by: { $0.frame.width < $1.frame.width }),
                   let document = form.documentView, document.frame.height > form.contentView.bounds.height {
                    document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.frame.height : 0))
                    try await Task.sleep(nanoseconds: 300_000_000)
                    try snapshot(host, pane).write(to: output.appendingPathComponent("\(name)-end.png"))
                }
                window.contentView = nil
            }
        }
        print("Rendered \(rendered.count) Settings panes to \(output.path)")
    }

    @MainActor
    static func snapshot(_ host: NSView, _ pane: PreferencesTab) throws -> Data {
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw Failure(description: "Could not allocate a bitmap for \(pane)")
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw Failure(description: "Could not encode \(pane)")
        }
        return png
    }

    /// The detail pane's title band is the window graphite, not a system or workshop colour.
    static func requireGraphite(_ png: Data, _ name: String) throws {
        guard let bitmap = NSBitmapImageRep(data: png) else { throw Failure(description: "Could not decode \(name)") }
        let scale = bitmap.pixelsWide / 740
        let expected = Graphite.window.usingColorSpace(bitmap.colorSpace)!
        guard let found = bitmap.colorAt(x: 720 * scale, y: 6 * scale),
              abs(found.redComponent - expected.redComponent) < 0.02, abs(found.blueComponent - expected.blueComponent) < 0.02 else {
            throw Failure(description: "\(name) detail must sit on the window graphite (found \(String(describing: bitmap.colorAt(x: 720 * scale, y: 6 * scale))))")
        }
    }

    @MainActor
    static func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { subview -> [NSScrollView] in
            if let scroll = subview as? NSScrollView { return [scroll] }
            return scrollViews(in: subview)
        }
    }
}
