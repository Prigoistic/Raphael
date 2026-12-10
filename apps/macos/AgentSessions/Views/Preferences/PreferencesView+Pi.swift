import SwiftUI
import AppKit

extension PreferencesView {
    var piTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: piAgentEnabled)
            AgentToolSection(
                name: "Pi CLI",
                isCustom: !piSettings.binaryPath.isEmpty,
                customPath: Binding(get: { piSettings.binaryPath }, set: { piSettings.setBinaryPath($0) }),
                placeholder: "/path/to/pi",
                version: piVersionString,
                resolvedPath: piResolvedPath,
                isMissing: piProbeState == .failure && piVersionString == nil,
                installHint: "Install Pi from pi.dev and ensure `pi` is on PATH.",
                customPathError: piProbeState == .failure ? "Invalid Pi binary path." : nil,
                onAuto: {
                    piSettings.setBinaryPath("")
                    schedulePiProbe()
                },
                onChoose: pickPiBinary,
                onCheckVersion: probePi
            )
            .onSubmit { schedulePiProbe() }
            .onChange(of: piSettings.binaryPath) { _, _ in schedulePiProbe() }

            Section {
                AgentAvailabilityRow(source: .pi)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $piSessionsPath,
                                    prompt: "~/.pi/agent/sessions",
                                    isValid: piSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickPiSessionsFolder)
                    .onSubmit {
                        validatePiSessionsPath()
                        commitPiSessionsPathIfValid()
                    }
                    .onChange(of: piSessionsPath) { _, _ in schedulePiSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Pi writes JSONL v3 session files. Override only when you use a non-default Pi agent directory.")
            }
        }
        .onAppear {
            schedulePiProbe()
        }
    }

    func pickPiBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Pi CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the pi executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            piSettings.setBinaryPath(url.path)
            schedulePiProbe()
        }
    }

    func validatePiSessionsPath() {
        guard !piSessionsPath.isEmpty else {
            piSessionsPathValid = true
            return
        }
        let expanded = (piSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        piSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    func commitPiSessionsPathIfValid() {
        guard piSessionsPathValid else { return }
        UserDefaults.standard.set(piSessionsPath, forKey: PreferencesKey.Paths.piSessionsRootOverride)
    }

    func schedulePiSessionsPathValidation() {
        piSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validatePiSessionsPath()
            commitPiSessionsPathIfValid()
        }
        piSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickPiSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Pi Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Pi sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !piSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (piSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".pi/agent/sessions")
        }

        if panel.runModal() == .OK, let url = panel.url {
            piSessionsPath = url.path
            validatePiSessionsPath()
            commitPiSessionsPathIfValid()
        }
    }
}
