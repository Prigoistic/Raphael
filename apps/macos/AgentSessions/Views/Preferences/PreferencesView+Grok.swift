import SwiftUI
import AppKit

extension PreferencesView {
    var grokTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: grokAgentEnabled)
            AgentToolSection(
                name: "Grok CLI",
                isCustom: !grokSettings.binaryPath.isEmpty,
                customPath: Binding(get: { grokSettings.binaryPath }, set: { grokSettings.setBinaryPath($0) }),
                placeholder: "/path/to/grok",
                version: grokVersionString,
                resolvedPath: grokResolvedPath,
                isMissing: grokProbeState == .failure && grokVersionString == nil,
                installHint: "Install it from code.grok.com and ensure `grok` is on PATH.",
                customPathError: grokProbeState == .failure ? "Invalid Grok binary path." : nil,
                footer: "Used for the copied resume command and Resume in Terminal. Grok resumes by session id (`--resume`), falling back to `--continue` for the working directory.",
                onAuto: {
                    grokSettings.setBinaryPath("")
                    scheduleGrokProbe()
                },
                onChoose: pickGrokBinary,
                onCheckVersion: probeGrok
            )
            .onSubmit { scheduleGrokProbe() }
            .onChange(of: grokSettings.binaryPath) { _, _ in scheduleGrokProbe() }

            Section {
                AgentAvailabilityRow(source: .grok)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $grokSessionsPath,
                                    prompt: "~/.grok/sessions",
                                    isValid: grokSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickGrokSessionsFolder)
                    .onSubmit {
                        validateGrokSessionsPath()
                        commitGrokSessionsPathIfValid()
                    }
                    .onChange(of: grokSessionsPath) { _, _ in scheduleGrokSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Grok writes one folder per session, holding chat_history.jsonl beside summary.json. Override only when GROK_HOME points elsewhere.")
            }
        }
        .onAppear {
            scheduleGrokProbe()
        }
    }

    func pickGrokBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Grok CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the grok executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            grokSettings.setBinaryPath(url.path)
            scheduleGrokProbe()
        }
    }

    func validateGrokSessionsPath() {
        guard !grokSessionsPath.isEmpty else {
            grokSessionsPathValid = true
            return
        }
        let expanded = (grokSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        grokSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    func commitGrokSessionsPathIfValid() {
        guard grokSessionsPathValid else { return }
        UserDefaults.standard.set(grokSessionsPath, forKey: PreferencesKey.Paths.grokSessionsRootOverride)
    }

    func scheduleGrokSessionsPathValidation() {
        grokSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateGrokSessionsPath()
            commitGrokSessionsPathIfValid()
        }
        grokSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickGrokSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Grok Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Grok sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !grokSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (grokSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grok/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            grokSessionsPath = url.path
            validateGrokSessionsPath()
            commitGrokSessionsPathIfValid()
        }
    }
}
