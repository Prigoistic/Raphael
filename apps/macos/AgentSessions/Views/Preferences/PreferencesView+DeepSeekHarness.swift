import SwiftUI
import AppKit

extension PreferencesView {
    /// Browse-only DeepSeek Harness pane: no binary override, no resume action,
    /// no network work. Sessions-root override only. The enabled toggle lives in General.
    var deepseekHarnessTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: deepSeekHarnessAgentEnabled)
            Section {
                AgentAvailabilityRow(source: .deepseekHarness)
                LabeledContent("Resolved Path") { SettingsPath(text: resolvedDeepSeekHarnessSessionsPath) }
                SettingsFolderField(title: "Sessions Folder",
                                    path: $deepSeekHarnessSessionsPath,
                                    prompt: "~/.dsh/sessions",
                                    isValid: deepSeekHarnessSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickDeepSeekHarnessSessionsFolder)
                    .onSubmit {
                        validateDeepSeekHarnessSessionsPath()
                        commitDeepSeekHarnessSessionsPathIfValid()
                    }
                    .onChange(of: deepSeekHarnessSessionsPath) { _, _ in
                        scheduleDeepSeekHarnessSessionsPathValidation()
                    }
            } header: {
                Text("Sessions")
            } footer: {
                Text("A custom folder wins when it points directly at the sessions root. Otherwise Raphael uses $DSH_HOME/sessions when $DSH_HOME is set, then ~/.dsh/sessions.")
            }

            Section {
                Text("Browses and searches local v0–v3 plain (.jsonl) and Zstandard (.jsonl.zstd) sessions. Not offered: resume in Terminal, live sessions, DSH archive-state mirroring, attachment-byte lookup, or usage telemetry.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("Limitations")
            }
        }
        .onAppear {
            deepSeekHarnessSessionsPath = UserDefaults.standard.string(forKey: DeepSeekHarnessSettings.Keys.rootOverride) ?? ""
            validateDeepSeekHarnessSessionsPath()
        }
    }

    /// The sessions root the indexer resolves from the current override, using
    /// the same `DeepSeekHarnessDiscovery` truth the refresh path reads. Path
    /// computation only — no filesystem inspection.
    var resolvedDeepSeekHarnessSessionsPath: String {
        let override = DeepSeekHarnessSettings.normalizedOverride(deepSeekHarnessSessionsPath)
        return DeepSeekHarnessDiscovery(customRoot: override.isEmpty ? nil : override)
            .sessionsRoot().path
    }

    func validateDeepSeekHarnessSessionsPath() {
        let trimmed = DeepSeekHarnessSettings.normalizedOverride(deepSeekHarnessSessionsPath)
        guard !trimmed.isEmpty else {
            deepSeekHarnessSessionsPathValid = true
            return
        }
        let expanded = (trimmed as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        deepSeekHarnessSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    /// Persists through the single `DeepSeekHarnessSettings.Keys.rootOverride`
    /// key the indexer already reads on its next refresh; no explicit reload
    /// call, matching the Fx/Cline root-only commit path.
    func commitDeepSeekHarnessSessionsPathIfValid() {
        guard deepSeekHarnessSessionsPathValid else { return }
        let trimmed = DeepSeekHarnessSettings.normalizedOverride(deepSeekHarnessSessionsPath)
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: DeepSeekHarnessSettings.Keys.rootOverride)
        } else {
            UserDefaults.standard.set(trimmed, forKey: DeepSeekHarnessSettings.Keys.rootOverride)
        }
    }

    func scheduleDeepSeekHarnessSessionsPathValidation() {
        deepSeekHarnessSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateDeepSeekHarnessSessionsPath()
            commitDeepSeekHarnessSessionsPathIfValid()
        }
        deepSeekHarnessSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickDeepSeekHarnessSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select DeepSeek Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the DeepSeek sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !deepSeekHarnessSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (deepSeekHarnessSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".dsh/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            deepSeekHarnessSessionsPath = url.path
            validateDeepSeekHarnessSessionsPath()
            commitDeepSeekHarnessSessionsPathIfValid()
        }
    }
}
