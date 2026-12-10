import SwiftUI
import AppKit

extension PreferencesView {
    var kimiTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: kimiAgentEnabled)
            AgentToolSection(
                name: "Kimi Code CLI",
                isCustom: !kimiSettings.binaryPath.isEmpty,
                customPath: Binding(get: { kimiSettings.binaryPath }, set: { kimiSettings.setBinaryPath($0) }),
                placeholder: "/path/to/kimi",
                version: kimiVersionString,
                resolvedPath: kimiResolvedPath,
                isMissing: kimiProbeState == .failure && kimiVersionString == nil,
                installHint: "Install it from code.kimi.com and ensure `kimi` is on PATH.",
                customPathError: kimiProbeState == .failure ? "Invalid Kimi Code binary path." : nil,
                footer: "Used for the copied resume command and Resume in Terminal. Kimi resumes by session id (`--session`), falling back to `--continue` for the working directory.",
                onAuto: {
                    kimiSettings.setBinaryPath("")
                    scheduleKimiProbe()
                },
                onChoose: pickKimiBinary,
                onCheckVersion: probeKimi
            )
            .onSubmit { scheduleKimiProbe() }
            .onChange(of: kimiSettings.binaryPath) { _, _ in scheduleKimiProbe() }

            Section {
                AgentAvailabilityRow(source: .kimi)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $kimiSessionsPath,
                                    prompt: "~/.kimi-code/sessions",
                                    isValid: kimiSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickKimiSessionsFolder)
                    .onSubmit {
                        validateKimiSessionsPath()
                        commitKimiSessionsPathIfValid()
                    }
                    .onChange(of: kimiSessionsPath) { _, _ in scheduleKimiSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Kimi Code writes one wire.jsonl journal per agent. Override only when KIMI_CODE_HOME points elsewhere.")
            }
        }
        .onAppear {
            scheduleKimiProbe()
        }
    }

    func pickKimiBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Kimi Code CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the kimi executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            kimiSettings.setBinaryPath(url.path)
            scheduleKimiProbe()
        }
    }

    func validateKimiSessionsPath() {
        guard !kimiSessionsPath.isEmpty else {
            kimiSessionsPathValid = true
            return
        }
        let expanded = (kimiSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        kimiSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    func commitKimiSessionsPathIfValid() {
        guard kimiSessionsPathValid else { return }
        UserDefaults.standard.set(kimiSessionsPath, forKey: PreferencesKey.Paths.kimiSessionsRootOverride)
    }

    func scheduleKimiSessionsPathValidation() {
        kimiSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateKimiSessionsPath()
            commitKimiSessionsPathIfValid()
        }
        kimiSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickKimiSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Kimi Code Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Kimi Code sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !kimiSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (kimiSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".kimi-code/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            kimiSessionsPath = url.path
            validateKimiSessionsPath()
            commitKimiSessionsPathIfValid()
        }
    }
}
