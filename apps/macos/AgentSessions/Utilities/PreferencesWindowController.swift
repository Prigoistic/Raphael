import SwiftUI
import AppKit

@MainActor final class PreferencesWindowController: NSObject, NSWindowDelegate {
    static let shared = PreferencesWindowController()

    private var window: NSWindow?
    private var hostingView: NSHostingView<AnyView>?
    private weak var indexer: SessionIndexer?
    private weak var updaterController: UpdaterController?
    private var initialTab: PreferencesTab = .general

    func show(indexer: SessionIndexer,
              updaterController: UpdaterController,
              initialTab: PreferencesTab = .general) {
        self.indexer = indexer
        self.updaterController = updaterController
        self.initialTab = initialTab
        let wrapped = makeRootView()

        if let win = window, let hv = hostingView {
            hv.rootView = wrapped
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hv = NSHostingView(rootView: wrapped)

        let win = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.contentView = hv
        win.title = String(localized: "Settings", comment: "Title of the Settings window.")
        win.isReleasedWhenClosed = false
        win.center()
        win.setFrameAutosaveName("PreferencesWindow")
        let size = NSSize(width: 740, height: 520)
        win.setContentSize(size)
        win.contentMinSize = size
        win.delegate = self
        self.window = win
        hostingView = hv
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

    }

    func windowWillClose(_ notification: Notification) {
        // Keep controller but drop the window so it can be rebuilt later
        if let win = notification.object as? NSWindow, win == window {
            window = nil
            hostingView = nil
        }
    }
}

private struct PreferencesWindowRoot: View {
    let initialTab: PreferencesTab
    let indexer: SessionIndexer
    let updaterController: UpdaterController

    var body: some View {
        // `.id(initialTab)` so reopening the already-open window at a different
        // tab actually switches: without it SwiftUI preserves PreferencesView's
        // @State selection across the rootView swap and stays on the last pane.
        let content = PreferencesView(initialTab: initialTab)
            .id(initialTab)
            .environmentObject(indexer)
            .environmentObject(indexer.columnVisibility)
            .environmentObject(updaterController)

        content
    }
}

private extension PreferencesWindowController {
    func makeRootView() -> AnyView {
        guard let indexer, let updaterController else {
            return AnyView(EmptyView())
        }
        return AnyView(
            PreferencesWindowRoot(
                initialTab: initialTab,
                indexer: indexer,
                updaterController: updaterController
            )
        )
    }
}
