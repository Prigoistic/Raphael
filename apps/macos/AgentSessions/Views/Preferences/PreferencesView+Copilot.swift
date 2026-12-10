import SwiftUI
import AppKit

extension PreferencesView {
    var copilotCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: copilotAgentEnabled)
            Group {
                AgentToolSection(
                    name: "GitHub Copilot CLI",
                    isCustom: !copilotSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { copilotSettings.binaryPath }, set: { copilotSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/copilot",
                    version: copilotVersionString,
                    resolvedPath: copilotResolvedPath,
                    isMissing: copilotProbeState == .failure && copilotVersionString == nil,
                    installHint: "Install via Homebrew or download from GitHub Copilot CLI releases.",
                    customPathError: copilotProbeState == .failure ? "Invalid Copilot binary path." : nil,
                    update: .init(title: agentUpdateButtonTitle(for: .copilot), isBusy: isAgentUpdateBusy(.copilot)) { runAgentUpdateFlow(for: .copilot) },
                    onAuto: {
                        copilotSettings.setBinaryPath("")
                        scheduleCopilotProbe()
                    },
                    onChoose: pickCopilotBinary,
                    onCheckVersion: probeCopilot
                )
                .onSubmit { scheduleCopilotProbe() }
                .onChange(of: copilotSettings.binaryPath) { _, _ in scheduleCopilotProbe() }

                Section {
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $copilotSessionsPath,
                                        prompt: "~/.copilot/session-state",
                                        isValid: copilotSessionsPathValid,
                                        invalidMessage: "Folder does not exist or is not a directory.",
                                        onChoose: pickCopilotSessionsFolder)
                        .onSubmit {
                            validateCopilotSessionsPath()
                            commitCopilotSessionsPathIfValid()
                        }
                        .onChange(of: copilotSessionsPath) { _, _ in
                            copilotSessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem {
                                validateCopilotSessionsPath()
                                commitCopilotSessionsPathIfValid()
                            }
                            copilotSessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                }
            }
            .disabled(!copilotAgentEnabled)
        }
        .onAppear {
            scheduleCopilotProbe()
        }
    }

    // MARK: - Copilot Probe

    func probeCopilot() {
        if copilotProbeState == .probing { return }
        copilotProbeState = .probing
        copilotVersionString = nil
        copilotResolvedPath = nil
        let override = copilotSettings.binaryPath.isEmpty ? nil : copilotSettings.binaryPath
        DispatchQueue.global(qos: .userInitiated).async {
            let env = CopilotCLIEnvironment()
            let result = env.probe(customPath: override)
            DispatchQueue.main.async {
                switch result {
                case .success(let res):
                    self.copilotVersionString = res.versionString
                    self.copilotResolvedPath = res.binaryURL.path
                    self.copilotProbeState = .success
                    self.copilotCLIAvailable = true
                case .failure:
                    self.copilotVersionString = nil
                    self.copilotResolvedPath = nil
                    self.copilotProbeState = .failure
                    self.copilotCLIAvailable = false
                }
            }
        }
    }

    // MARK: - Copilot Pickers

    func pickCopilotBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select GitHub Copilot CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the copilot executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false

        // Suggest common locations
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            copilotSettings.setBinaryPath(url.path)
            scheduleCopilotProbe()
        }
    }

    func pickCopilotSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Copilot Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose a folder where Copilot session-state logs are stored", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if !copilotSessionsPath.isEmpty {
            let expanded = (copilotSessionsPath as NSString).expandingTildeInPath
            panel.directoryURL = URL(fileURLWithPath: expanded)
        } else if let homeDir = FileManager.default.homeDirectoryForCurrentUser as URL? {
            panel.directoryURL = homeDir.appendingPathComponent(".copilot/session-state")
        }

        if panel.runModal() == .OK, let url = panel.url {
            copilotSessionsPath = url.path
            validateCopilotSessionsPath()
            commitCopilotSessionsPathIfValid()
        }
    }

    // MARK: - Copilot Path Validation

    func validateCopilotSessionsPath() {
        guard !copilotSessionsPath.isEmpty else {
            copilotSessionsPathValid = true
            return
        }
        let expanded = (copilotSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        copilotSessionsPathValid = exists && isDir.boolValue
    }

    func commitCopilotSessionsPathIfValid() {
        guard copilotSessionsPathValid else { return }
        // @AppStorage persists automatically; indexers update on refresh.
    }
}
