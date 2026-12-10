import SwiftUI
import AppKit

extension PreferencesView {
    var hermesCLITab: some View {
        Form {
            AgentDisabledNotice(isEnabled: hermesAgentEnabled)
            Group {
                AgentToolSection(
                    name: "Hermes CLI",
                    isCustom: !hermesSettings.binaryPath.isEmpty,
                    customPath: Binding(get: { hermesSettings.binaryPath }, set: { hermesSettings.setBinaryPath($0) }),
                    placeholder: "/path/to/hermes",
                    version: hermesVersionString,
                    resolvedPath: hermesResolvedPath,
                    isMissing: hermesProbeState == .failure && hermesVersionString == nil,
                    installHint: "Install Hermes Agent and ensure `hermes` is on PATH.",
                    customPathError: hermesProbeState == .failure ? "Invalid Hermes binary path." : nil,
                    onAuto: {
                        hermesSettings.setBinaryPath("")
                        scheduleHermesProbe()
                    },
                    onChoose: pickHermesBinary,
                    onCheckVersion: probeHermes
                )
                .onSubmit { scheduleHermesProbe() }
                .onChange(of: hermesSettings.binaryPath) { _, _ in scheduleHermesProbe() }

                Section {
                    AgentAvailabilityRow(source: .hermes)
                    SettingsFolderField(title: "Sessions Folder",
                                        path: $hermesSessionsPath,
                                        prompt: "~/.hermes/sessions",
                                        isValid: hermesSessionsPathValid,
                                        invalidMessage: "Folder does not exist or is not a directory.",
                                        onChoose: pickHermesSessionsFolder)
                        .onSubmit {
                            validateHermesSessionsPath()
                            commitHermesSessionsPathIfValid()
                        }
                        .onChange(of: hermesSessionsPath) { _, _ in
                            hermesSessionsPathDebounce?.cancel()
                            let work = DispatchWorkItem {
                                validateHermesSessionsPath()
                                commitHermesSessionsPathIfValid()
                            }
                            hermesSessionsPathDebounce = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                        }
                } header: {
                    Text("Sessions")
                }
            }
            .disabled(!hermesAgentEnabled)
        }
        .onAppear {
            scheduleHermesProbe()
        }
    }

    func probeHermes() {
        if hermesProbeState == .probing { return }
        hermesProbeState = .probing
        hermesVersionString = nil
        hermesResolvedPath = nil
        let override = hermesSettings.binaryPath.isEmpty ? nil : hermesSettings.binaryPath
        DispatchQueue.global(qos: .userInitiated).async {
            let env = HermesCLIEnvironment()
            let result = env.probe(customPath: override)
            DispatchQueue.main.async {
                switch result {
                case .success(let res):
                    self.hermesVersionString = res.versionString
                    self.hermesResolvedPath = res.binaryURL.path
                    self.hermesProbeState = .success
                    self.hermesCLIAvailable = true
                case .failure:
                    self.hermesVersionString = nil
                    self.hermesResolvedPath = nil
                    self.hermesProbeState = .failure
                    self.hermesCLIAvailable = false
                }
            }
        }
    }

    func scheduleHermesProbe() {
        hermesProbeDebounce?.cancel()
        let work = DispatchWorkItem { probeHermes() }
        hermesProbeDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    func pickHermesBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Hermes CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the hermes executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            hermesSettings.setBinaryPath(url.path)
            scheduleHermesProbe()
        }
    }

    func pickHermesSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Hermes Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose a folder where Hermes canonical session JSON files are stored", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !hermesSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (hermesSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".hermes/sessions")
        }
        if panel.runModal() == .OK, let url = panel.url {
            hermesSessionsPath = url.path
            validateHermesSessionsPath()
            commitHermesSessionsPathIfValid()
        }
    }

    func validateHermesSessionsPath() {
        guard !hermesSessionsPath.isEmpty else {
            hermesSessionsPathValid = true
            return
        }
        let expanded = (hermesSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir)
        hermesSessionsPathValid = exists && isDir.boolValue
    }

    func commitHermesSessionsPathIfValid() {
        guard hermesSessionsPathValid else { return }
        let expanded = (hermesSessionsPath as NSString).expandingTildeInPath
        UserDefaults.standard.set(expanded, forKey: PreferencesKey.Paths.hermesSessionsRootOverride)
    }
}
