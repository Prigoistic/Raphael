import AppKit
import SwiftUI
import Combine

/// Boxes a `UsageAuthStatus` so it can ride on an `NSMenuItem.representedObject`
/// (Any?) and be recovered in the click handler that opens the Fix dialog.
private final class AuthStatusBox {
    let status: UsageAuthStatus
    init(status: UsageAuthStatus) { self.status = status }
}

@MainActor
final class StatusItemController: NSObject {
    private let indexer: SessionIndexer
    private let claudeIndexer: ClaudeSessionIndexer
    private let opencodeIndexer: OpenCodeSessionIndexer
    private let activeSessions: CodexActiveSessionsModel
    private let codexStatus: CodexUsageModel
    private let claudeStatus: ClaudeUsageModel

    init(indexer: SessionIndexer,
         claudeIndexer: ClaudeSessionIndexer,
         opencodeIndexer: OpenCodeSessionIndexer,
         activeSessions: CodexActiveSessionsModel,
         codexStatus: CodexUsageModel,
         claudeStatus: ClaudeUsageModel) {
        self.indexer = indexer
        self.claudeIndexer = claudeIndexer
        self.opencodeIndexer = opencodeIndexer
        self.activeSessions = activeSessions
        self.codexStatus = codexStatus
        self.claudeStatus = claudeStatus
        super.init()
    }

    /// The status item is retired: the menu bar strip shows this menu on click
    /// (`QuotaStripController.menuProvider`). Kept so existing callers stay valid.
    func setEnabled(_ enabled: Bool) {}

    /// The strip's click menu: the old menu bar item's menu without its label options.
    func makeMenu() -> NSMenu { buildMenu() }

    // MARK: - Menu
    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let summary = AgentCockpitHUDView.liveSessionSummary(activeCodex: activeSessions)
        menu.addItem(makeTitleItem("Local agents: \(summary.activeCount) working · \(summary.waitingCount) open / idle"))
        menu.addItem(makeActionItem(title: "Open Raphael", action: #selector(openAgentSessions)))
        menu.addItem(makeActionItem(title: "Move activity to Desktop", action: #selector(moveToFloatingWindow)))
        menu.addItem(makeActionItem(title: "Active agent settings…", action: #selector(openQuotaMeterPreferences)))
        menu.addItem(.separator())
        menu.addItem(makeActionItem(title: "Quit Raphael", action: #selector(quitApp)))
        return menu
    }

    private func makeTitleItem(_ title: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.isEnabled = false
        return it
    }
    private func makeActionItem(title: String, action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = self
        return it
    }
    private func makeAuthAlertItem(provider: AuthProvider, status: UsageAuthStatus) -> NSMenuItem {
        let it = NSMenuItem(title: authAlertText(provider: provider, state: status.state), action: #selector(handleAuthRemediation(_:)), keyEquivalent: "")
        it.target = self
        it.representedObject = AuthStatusBox(status: status)
        let symbolName: String
        let tint: NSColor
        switch status.state {
        case .expired:
            symbolName = "clock.badge.exclamationmark"
            tint = .systemOrange
        case .accountUnavailable:
            symbolName = "person.crop.circle.badge.exclamationmark"
            tint = .systemOrange
        case .cliNotInstalled:
            symbolName = "bolt.horizontal.circle"
            tint = .secondaryLabelColor
        default:
            symbolName = "exclamationmark.triangle.fill"
            tint = .systemRed
        }
        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            it.image = symbol.withSymbolConfiguration(.init(paletteColors: [tint]))
        }
        return it
    }
    private func authAlertText(provider: AuthProvider, state: UsageAuthState) -> String {
        let name = provider.displayName
        switch state {
        case .signedOut: return String(localized: "\(name) signed out — Fix…", comment: "Menu command for repairing a signed-out provider; provider name remains verbatim.")
        case .expired: return String(localized: "\(name) session expired — Fix…", comment: "Menu command for repairing an expired provider session; provider name remains verbatim.")
        case .accountUnavailable: return String(localized: "\(name) account access unavailable — Fix…", comment: "Menu command for unavailable provider account access; provider name remains verbatim.")
        case .cliNotInstalled: return String(localized: "\(name) CLI not installed — Fix…", comment: "Menu command for a missing provider CLI; provider name remains verbatim.")
        default: return name
        }
    }

    /// Clicking a menu-bar auth alert opens the shared guided Fix dialog — the
    /// same one the footer/HUD "Fix…" buttons open — so remediation is one
    /// consistent, explained flow rather than a dead-end Preferences pane.
    @objc private func handleAuthRemediation(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? AuthStatusBox else {
            openUsagePreferences(); return
        }
        AuthFixWindowController.shared.show(status: box.status)
    }

    // MARK: - Actions
    @objc private func openQuotaMeterPreferences() {
        if let updater = UpdaterController.shared {
            PreferencesWindowController.shared.show(indexer: indexer, updaterController: updater, initialTab: .agentCockpit)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func moveToFloatingWindow() {
        UserDefaults.standard.set(QuotaMeterPlacement.floating.rawValue, forKey: PreferencesKey.quotaMeterPlacement)
    }
    @objc private func openUsagePreferences() {
        if let updater = UpdaterController.shared {
            PreferencesWindowController.shared.show(indexer: indexer, updaterController: updater, initialTab: .usageTracking)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc private func openAgentSessions() {
        AppWindowRouter.showAgentSessionsWindow()
    }
    @objc private func hideAgentSessions() {
        AppWindowRouter.closeAgentSessionsWindow()
    }
    @objc private func refreshCodexHard() {
        let d = UserDefaults.standard
        let codexTrackingEnabled = (d.object(forKey: PreferencesKey.Agents.codexEnabled) as? Bool ?? true)
            && (d.object(forKey: PreferencesKey.codexUsageEnabled) as? Bool ?? false)
        guard codexTrackingEnabled else { return }
        ProbeCoordinator.shared.request(.codex) { report in
            guard case .codex(let diag) = report else { return }
            if !diag.success { self.presentFailureAlert(title: "Codex Probe Failed", diagnostics: diag) }
        }
    }
    @objc private func refreshClaudeHard() {
        let d = UserDefaults.standard
        let claudeTrackingEnabled = (d.object(forKey: PreferencesKey.Agents.claudeEnabled) as? Bool ?? true)
            && (d.object(forKey: PreferencesKey.claudeUsageEnabled) as? Bool ?? false)
        guard claudeTrackingEnabled else { return }
        ProbeCoordinator.shared.request(.claude) { report in
            guard case .claude(let diag) = report else { return }
            if !diag.success { self.presentFailureAlert(title: "Claude Probe Failed", diagnostics: diag) }
            else if diag.unavailableMessage != nil { self.presentFailureAlert(title: "Claude Probe Unavailable", diagnostics: diag) }
        }
    }
    @objc private func copyClaudeCommand() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString("claude", forType: .string)
    }
    @objc private func toggleHideDockIcon() {
        DockIconPreferenceController.toggleDockIconHidden()
    }
    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
    // Lightweight replica of reset line
    private func resetLine(label: String, percent: Int, reset: String) -> String {
        let trimmed = reset.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == UsageStaleThresholds.unavailableCopy {
            return "\(label) --  \(UsageStaleThresholds.localizedUnavailableCopy)"
        }
        let mode = UsageDisplayMode.current()
        let clampedLeft = max(0, min(100, percent))
        let displayPercent = mode.numericPercent(fromLeft: clampedLeft)
        let suffix = String(localized: mode.suffix)
        return "\(label) \(displayPercent)% \(suffix)  \(trimmed.isEmpty ? "—" : trimmed)"
    }

    /// Per-line presentation for the Codex 5h/Wk menu rows: real data uses the
    /// existing `resetLine`; a recognized absence (provider intentionally
    /// omitted the window, e.g. OpenAI pausing the 5h limit) reads "no limit";
    /// a suspect payload (couldn't confidently classify it) reads "can't verify"
    /// instead of a dead "0%" line. Before the first successful poll we show a
    /// neutral "—" rather than falsely asserting "no limit".
    private func codexResetMenuTitle(label: String, percent: Int, reset: String, has: Bool) -> String {
        if codexStatus.quotaFetchIssue != nil {
            return String(localized: "\(label) --  Usage unavailable")
        }
        if has {
            return resetLine(label: label, percent: percent, reset: reset)
        } else if codexStatus.lastUpdate == nil {
            return String(localized: "\(label) —", comment: "Menu bar quota row before the first successful refresh; the quota label remains verbatim.")
        } else {
            return String(localized: "\(label) \(UsageLimitAbsenceCopy.localizedLabel(suspect: codexStatus.usageFormatSuspect))", comment: "Menu bar quota row for an absent or unverifiable limit; the quota label remains verbatim.")
        }
    }

    @objc private func retryCodexUsage() {
        codexStatus.refreshNow()
    }

    private func claudeResetLine(label: String, percent: Int, reset: String) -> String {
        // Same shared state as the footer and menu-bar face, so all three surfaces
        // read alike. Never a misleading "0% / no resets" (reads as exhausted):
        // `.reconnecting` says so, `.needsAction` shows unavailable (the auth-alert
        // row above carries the fix command).
        let quota = QuotaData.claude(from: claudeStatus)
        switch quota.presentationState {
        case .needsAction:
            return String(localized: "\(label) --  Usage unavailable", comment: "Menu bar quota row when usage needs action; the quota label remains verbatim.")
        case .idle:
            return String(localized: "\(label) --  No active session", comment: "Menu bar quota row when there is no active session; the quota label remains verbatim.")
        case .reconnecting:
            let caption = String(localized: quota.reconnectingCaption)
            return String(localized: "\(label) --  \(caption)", comment: "Menu bar quota row while reconnecting; the quota label remains verbatim.")
        case .live:
            return resetLine(label: label, percent: percent, reset: reset)
        }
    }
}

// MARK: - Stale + Helpers
extension StatusItemController {
    private func staleAwareResetText(kind: String, source: UsageTrackingSource, raw: String, lastUpdate: Date?, eventTimestamp: Date?) -> String {
        return formatResetDisplayForMenu(kind: kind, source: source, raw: raw, lastUpdate: lastUpdate, eventTimestamp: eventTimestamp)
    }

    private func presentFailureAlert(title: LocalizedStringResource, diagnostics: Any) {
        let alert = NSAlert()
        alert.messageText = String(localized: title)
        if let d = diagnostics as? CodexProbeDiagnostics {
            alert.informativeText = "Exit: \(d.exitCode)\nScript: \(d.scriptPath)\nWORKDIR: \(d.workdir)\n\n— stdout —\n\(d.stdout)\n\n— stderr —\n\(d.stderr)"
        } else if let d = diagnostics as? ClaudeProbeDiagnostics {
            alert.informativeText = "Exit: \(d.exitCode)\nScript: \(d.scriptPath)\nWORKDIR: \(d.workdir)\n\n— stdout —\n\(d.stdout)\n\n— stderr —\n\(d.stderr)"
        }
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "OK", comment: "Confirmation button in a probe failure alert."))
        // Sheet on a real titled window when one is visible; the strip's borderless panel can
        // be the first window and cannot host a sheet, so fall back to an app-modal alert.
        if let win = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
            alert.beginSheetModal(for: win) { _ in }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
