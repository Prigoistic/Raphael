import AppKit
import XCTest
@testable import AgentSessions

final class ActivationPolicyDeciderTests: XCTestCase {
    func testDockActivationPolicySafety() {
        XCTAssertEqual(ActivationPolicyDecider.policy(hideDockIcon: true, pinnedCockpitAvailable: true), .accessory)
        XCTAssertEqual(ActivationPolicyDecider.policy(hideDockIcon: true, pinnedCockpitAvailable: false), .regular)
        XCTAssertEqual(ActivationPolicyDecider.policy(hideDockIcon: false, pinnedCockpitAvailable: true), .regular)
    }

    func testAppBundleLaunchesAsUIElementCapableApp() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool, true)
    }

    func testAppBundleRegistersTheRaphaelURLScheme() {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = types?.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertEqual(schemes, [RaphaelLink.scheme])
    }

    func testDockIconPreferenceToggleUsesPinnedCockpit() {
        let defaults = UserDefaults(suiteName: "DockIconPreferenceControllerPinnedCockpitTests")!
        defaults.removePersistentDomain(forName: "DockIconPreferenceControllerPinnedCockpitTests")
        defaults.set(true, forKey: PreferencesKey.Cockpit.codexActiveSessionsEnabled)
        defaults.set(true, forKey: PreferencesKey.Cockpit.hudPinned)

        XCTAssertEqual(DockIconPreferenceController.dockIconMenuTitle(defaults: defaults), "Hide Dock Icon")
        let hidden = DockIconPreferenceController.toggleDockIconHidden(defaults: defaults)

        XCTAssertTrue(hidden)
        XCTAssertTrue(defaults.bool(forKey: PreferencesKey.Advanced.hideDockIcon))
        XCTAssertTrue(DockIconPreferenceController.hasDockHiddenReachability(defaults: defaults))
        XCTAssertEqual(DockIconPreferenceController.dockIconMenuTitle(defaults: defaults), "Show Dock Icon")
    }

    func testReachabilityReconcileRestoresDockIconWithoutPinnedCockpit() {
        let defaults = UserDefaults(suiteName: "DockIconPreferenceControllerReconcileTests")!
        defaults.removePersistentDomain(forName: "DockIconPreferenceControllerReconcileTests")
        defaults.set(true, forKey: PreferencesKey.Advanced.hideDockIcon)

        DockIconPreferenceController.reconcileReachability(defaults: defaults)

        XCTAssertFalse(defaults.bool(forKey: PreferencesKey.Advanced.hideDockIcon))
    }

    func testReachabilityReconcilePreservesDockHiddenWhenPinnedCockpitIsAvailable() {
        let defaults = UserDefaults(suiteName: "DockIconPreferenceControllerPinnedReconcileTests")!
        defaults.removePersistentDomain(forName: "DockIconPreferenceControllerPinnedReconcileTests")
        defaults.set(true, forKey: PreferencesKey.Cockpit.codexActiveSessionsEnabled)
        defaults.set(true, forKey: PreferencesKey.Cockpit.hudPinned)
        defaults.set(true, forKey: PreferencesKey.Advanced.hideDockIcon)

        DockIconPreferenceController.reconcileReachability(defaults: defaults)

        XCTAssertTrue(defaults.bool(forKey: PreferencesKey.Advanced.hideDockIcon))
    }

    func testPinnedCockpitReachabilityRequiresLiveSessionsEnabled() {
        let defaults = UserDefaults(suiteName: "DockIconPreferenceControllerPinnedDisabledTests")!
        defaults.removePersistentDomain(forName: "DockIconPreferenceControllerPinnedDisabledTests")
        defaults.set(false, forKey: PreferencesKey.Cockpit.codexActiveSessionsEnabled)
        defaults.set(true, forKey: PreferencesKey.Cockpit.hudPinned)

        XCTAssertFalse(DockIconPreferenceController.isPinnedCockpitAvailable(defaults: defaults))
        XCTAssertFalse(DockIconPreferenceController.hasDockHiddenReachability(defaults: defaults))
    }

    @MainActor
    func testDockMenuOffersHideDockIconOnlyWithPinnedCockpit() {
        let defaults = UserDefaults.standard
        let keys = [PreferencesKey.Cockpit.codexActiveSessionsEnabled, PreferencesKey.Cockpit.hudPinned]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        let delegate = AgentSessionsApplicationDelegate()
        defaults.set(true, forKey: PreferencesKey.Cockpit.codexActiveSessionsEnabled)
        defaults.set(false, forKey: PreferencesKey.Cockpit.hudPinned)
        XCTAssertNil(delegate.applicationDockMenu(NSApplication.shared))

        defaults.set(true, forKey: PreferencesKey.Cockpit.hudPinned)
        XCTAssertEqual(delegate.applicationDockMenu(NSApplication.shared)?.items.first?.title, "Hide Dock Icon")
    }

    func testDockRecentAppCleanerRemovesOnlyAgentSessionsEntries() {
        let currentApp: [String: Any] = [
            "tile-data": [
                "bundle-identifier": "io.github.Prigoistic.Raphael",
                "file-label": "Agent Sessions"
            ]
        ]
        let currentAppByURL: [String: Any] = [
            "tile-data": [
                "file-label": "Agent Sessions",
                "file-data": [
                    "_CFURLString": "file:///Applications/Agent%20Sessions.app/"
                ]
            ]
        ]
        let otherApp: [String: Any] = [
            "tile-data": [
                "bundle-identifier": "com.apple.Safari",
                "file-label": "Safari"
            ]
        ]

        let cleaned = DockRecentAppCleaner.removingApp(
            from: [otherApp, currentApp, currentAppByURL],
            bundleIdentifier: "io.github.Prigoistic.Raphael",
            bundleURL: URL(string: "file:///Applications/Agent%20Sessions.app/")!
        )

        XCTAssertEqual(cleaned.count, 1)
        let tileData = (cleaned[0] as? [String: Any])?["tile-data"] as? [String: Any]
        XCTAssertEqual(tileData?["bundle-identifier"] as? String, "com.apple.Safari")
    }
}
