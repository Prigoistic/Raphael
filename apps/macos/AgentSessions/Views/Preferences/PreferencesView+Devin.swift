import SwiftUI
import AppKit

extension PreferencesView {
    var devinTab: some View {
        Form {
            AgentDisabledNotice(isEnabled: devinAgentEnabled)
            AgentToolSection(
                name: "Devin CLI",
                isCustom: !devinSettings.binaryPath.isEmpty,
                customPath: Binding(get: { devinSettings.binaryPath }, set: { devinSettings.setBinaryPath($0) }),
                placeholder: "/path/to/devin",
                version: devinVersionString,
                resolvedPath: devinResolvedPath,
                isMissing: devinProbeState == .failure && devinVersionString == nil,
                installHint: "Install it from devin.ai and ensure `devin` is on PATH.",
                customPathError: devinProbeState == .failure ? "Invalid Devin binary path." : nil,
                footer: "Used for the copied resume command and Resume in Terminal. Devin resumes by session id (`--resume`), falling back to `--continue` for the most recent conversation.",
                onAuto: {
                    devinSettings.setBinaryPath("")
                    scheduleDevinProbe()
                },
                onChoose: pickDevinBinary,
                onCheckVersion: probeDevin
            )
            .onSubmit { scheduleDevinProbe() }
            .onChange(of: devinSettings.binaryPath) { _, _ in scheduleDevinProbe() }

            Section {
                AgentAvailabilityRow(source: .devin)
                SettingsFolderField(title: "Sessions Folder",
                                    path: $devinSessionsPath,
                                    prompt: "~/.local/share/devin/cli",
                                    isValid: devinSessionsPathValid,
                                    invalidMessage: "Choose an existing directory.",
                                    onChoose: pickDevinSessionsFolder)
                    .onSubmit {
                        validateDevinSessionsPath()
                        commitDevinSessionsPathIfValid()
                    }
                    .onChange(of: devinSessionsPath) { _, _ in scheduleDevinSessionsPathValidation() }
            } header: {
                Text("Sessions")
            } footer: {
                Text("Devin keeps every session in one sessions.db. Override only when it lives elsewhere: choose the devin data folder or the cli folder that contains sessions.db.")
            }
        }
        .onAppear {
            scheduleDevinProbe()
        }
    }

    func pickDevinBinary() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Devin CLI Binary", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the devin executable file", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true)

        if panel.runModal() == .OK, let url = panel.url {
            devinSettings.setBinaryPath(url.path)
            scheduleDevinProbe()
        }
    }

    func validateDevinSessionsPath() {
        guard !devinSessionsPath.isEmpty else {
            devinSessionsPathValid = true
            return
        }
        let expanded = (devinSessionsPath as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        devinSessionsPathValid = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    func commitDevinSessionsPathIfValid() {
        guard devinSessionsPathValid else { return }
        UserDefaults.standard.set(devinSessionsPath, forKey: "DevinSessionsRootOverride")
    }

    func scheduleDevinSessionsPathValidation() {
        devinSessionsPathDebounce?.cancel()
        let work = DispatchWorkItem {
            validateDevinSessionsPath()
            commitDevinSessionsPathIfValid()
        }
        devinSessionsPathDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func pickDevinSessionsFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Select Devin Sessions Directory", comment: "Title in a file selection panel.")
        panel.message = String(localized: "Choose the Devin sessions folder", comment: "Instructions in a file selection panel.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !devinSessionsPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: (devinSessionsPath as NSString).expandingTildeInPath)
        } else {
            panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/devin/cli")
        }

        if panel.runModal() == .OK, let url = panel.url {
            devinSessionsPath = url.path
            validateDevinSessionsPath()
            commitDevinSessionsPathIfValid()
        }
    }
}
