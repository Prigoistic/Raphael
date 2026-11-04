import Foundation

@main
struct LocalSourcesChecks {
    static func main() throws {
        var count = 0
        func check(_ value: @autoclosure () -> Bool, _ message: String) {
            guard value() else { fatalError(message) }
            count += 1
        }
        let name = "RaphaelLocalSourcesChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for key in RaphaelLocalSources.retiredPreferenceKeys { defaults.set(true, forKey: key) }
        defaults.set(true, forKey: "AgentEnabledCodex")
        defaults.set(true, forKey: "AgentEnabledClaude")
        defaults.set(true, forKey: "CockpitCodexActiveSessionsEnabled")
        let roots = Data("example project roots".utf8)
        defaults.set(roots, forKey: "PersonalSearch.SourceRoots.v1")
        defaults.set("example custom session directory", forKey: "SessionsRootOverride")
        RaphaelLocalSources.configure(defaults: defaults)
        check(RaphaelLocalSources.retiredPreferenceKeys.allSatisfy { !defaults.bool(forKey: $0) }, "Legacy quota and cloud preferences must be retired")
        check(defaults.bool(forKey: "AgentEnabledCodex") && defaults.bool(forKey: "AgentEnabledClaude"), "Local agent sources must stay enabled")
        check(defaults.bool(forKey: "CockpitCodexActiveSessionsEnabled"), "Local presence tracking must stay enabled")
        check(defaults.data(forKey: "PersonalSearch.SourceRoots.v1") == roots, "Project roots must be preserved")
        check(defaults.string(forKey: "SessionsRootOverride") == "example custom session directory", "Local session directory must be preserved")
        let first = defaults.persistentDomain(forName: name)! as NSDictionary
        RaphaelLocalSources.configure(defaults: defaults)
        check(first.isEqual(to: defaults.persistentDomain(forName: name)!), "Repeated configuration must be idempotent")
        check(["usageTracking", "limitAlerts", "usageProbes", "menuBar"].allSatisfy { RaphaelLocalSources.preferencesDestination($0) == "agentCockpit" }, "Legacy account panes must route to local activity")
        check(RaphaelLocalSources.preferencesDestination("cursor") == "cursor", "Provider source settings must remain available")
        let codex = CodexActivationBoundary()
        codex.setEnabled(true)
        check(!codex.isEnabled && codex.starts == 0 && codex.authStatus == nil && !codex.isUpdating, "Enabling a legacy Codex control must not start account checks")
        codex.isEnabled = true
        codex.setEnabled(false)
        check(!codex.isEnabled && codex.stops == 1 && codex.starts == 0, "A previously enabled Codex monitor must stop")
        let claude = ClaudeActivationBoundary()
        claude.setEnabled(true)
        check(!claude.isEnabled && claude.starts == 0 && claude.authStatus == nil && !claude.isUpdating && !claude.loginRequired, "Enabling a legacy Claude control must not start account checks")
        claude.isEnabled = true
        claude.setEnabled(false)
        check(!claude.isEnabled && claude.stops == 1 && claude.starts == 0, "A previously enabled Claude monitor must stop")
        print("\(count) local-source behavior checks passed; no provider CLI or account client was run")
    }
}
