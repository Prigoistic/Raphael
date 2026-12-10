import SwiftUI
import AppKit

@MainActor
final class CodexImagesWindowController: NSObject, NSWindowDelegate {
    static let shared = CodexImagesWindowController()

    private var window: NSWindow?
    private var hostingView: NSHostingView<AnyView>?
    private var currentSession: Session?
    private let viewModel = ImageBrowserViewModel()

    func show(session: Session, allSessions: [Session]) {
        currentSession = session
        viewModel.updateSessions(allSessions: allSessions, seedSession: session)
        let wrapped = AnyView(CodexSessionImagesGalleryView(viewModel: viewModel))

        if let win = window, let hv = hostingView {
            hv.rootView = wrapped
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            viewModel.markWindowShown()
            return
        }

        let hv = NSHostingView(rootView: wrapped)

        let win = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.contentView = hv
        win.title = String(localized: "Image Browser", comment: "Title of the image browser window.")
        win.isReleasedWhenClosed = false
        let autosaveName = "CodexImagesWindow"
        win.setFrameAutosaveName(autosaveName)
        win.isRestorable = true
        win.minSize = NSSize(width: 720, height: 480)
        if !win.setFrameUsingName(autosaveName) {
            win.setContentSize(NSSize(width: 920, height: 640))
            win.center()
        }
        win.delegate = self
        self.window = win
        self.hostingView = hv
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        viewModel.markWindowShown()

    }

    func windowWillClose(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == window {
            window = nil
            hostingView = nil
            currentSession = nil
        }
    }

    func sendToBack() {
        window?.orderBack(nil)
    }
}
